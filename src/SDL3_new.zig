//! Zig-native, ABI-checked bindings for the SDL3 C API.
//!
//! This file is intentionally independent of `src/SDL3.zig`.  It exposes the
//! translated C module as `C` for escape-hatch use, while the public surface is
//! organised around Zig conventions: PascalCase types, snake_case methods,
//! enums/flags instead of bare integer constants, nullable pointers where the C
//! API allows null, slices for contiguous pointer+length pairs, and constructors
//! in the type namespace they construct.
//!
//! Every public non-opaque wrapper is an `extern` type with the same size and
//! alignment as its translated C counterpart.  Conversions live next to those
//! types (`to_c`/`from_c` and pointer variants) so callers can move between the
//! ergonomic wrapper and the raw ABI without hand-written casts.
//!
//! ### License: Zlib
//! ### Dependency Licenses:
//! - SDL3: (Zlib) https://github.com/libsdl-org/SDL/blob/main/LICENSE.txt
//! - SDL3 Zig bindings used for reference: (Multi/Zlib) https://github.com/castholm/SDL/blob/main/LICENSE.txt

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
const init_zero = std.mem.zeroes;
const assert = std.debug.assert;

const Root = @import("./_root.zig");
const VERSION = Root.VERSION;
const Types = Root.Types;
const Cast = Root.Cast;
const Flags = Root.Flags.Flags;
const Utils = Root.Utils;
const Assert = Root.Assert;
const assert_with_reason = Assert.assert_with_reason;
const assert_unreachable = Assert.assert_unreachable;
const DEBUG = std.debug.print;
const DEBUG_VAL = Root.Utils.DebugPrint.debug_val;

const LITTLE_ENDIAN = build.cpu.arch.endian() == .little;
const ColorBase = Root.Color.Color;

/// The raw translated SDL3 header.  This is public on purpose: the wrapper is
/// designed to be complete enough for normal use, but the ABI escape hatch
/// must remain available for new SDL functions and platform integration.
///
/// ### SDL LICENSE: https://github.com/libsdl-org/SDL/blob/main/LICENSE.txt
///
/// Copyright (C) 1997-2025 Sam Lantinga <slouken@libsdl.org>
///
/// This software is provided 'as-is', without any express or implied
/// warranty.  In no event will the authors be held liable for any damages
/// arising from the use of this software.
///
/// Permission is granted to anyone to use this software for any purpose,
/// including commercial applications, and to alter it and redistribute it
/// freely, subject to the following restrictions:
///
/// 1. The origin of this software must not be misrepresented; you must not
///    claim that you wrote the original software. If you use this software
///    in a product, an acknowledgment in the product documentation would be
///    appreciated but is not required.
/// 2. Altered source versions must be plainly marked as such, and must not be
///    misrepresented as being the original software.
/// 3. This notice may not be removed or altered from any source distribution.
///
/// ### SDL3 Zig Bindings license: https://github.com/castholm/SDL/blob/main/LICENSE.txt
pub const C = @import("sdl3_c");

const c_non_opaque_conversions = Cast.c_non_opaque_conversions;
const c_enum_conversions = Cast.c_enum_conversions;

fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    const Opaque = Cast.c_opaque_conversions(ZIG_TYPE, C_TYPE);
    return struct {
        pub const to_c = Opaque.to_c_ptr;
        pub const from_c = Opaque.from_c_ptr;
        pub const to_c_ptr = Opaque.to_c_ptr;
        pub const from_c_ptr = Opaque.from_c_ptr;
        pub const to_c_ptr_const = Opaque.to_c_ptr_const;
        pub const from_c_ptr_const = Opaque.from_c_ptr_const;
        pub const to_c_ptr_extern = Opaque.to_c_ptr_extern;
        pub const from_c_ptr_extern = Opaque.from_c_ptr_extern;
    };
}

fn c_enum_conversions_compat(comptime ZIG_TYPE: type, comptime C_TYPE_INTER: type, comptime C_TYPE_FINAL: type) type {
    return Cast.c_enum_conversions_compat(ZIG_TYPE, C_TYPE_INTER, C_TYPE_FINAL);
}

const EMPTY_STRING: [*:0]const u8 = "";

pub const Error = error{
    SDL_null_value,
    SDL_operation_failure,
    SDL_invalid_value,
    SDL_out_of_memory,
    SDL_custom_error,
};

inline fn ptr_cast_or_null_err(comptime T: type, result_ptr: anytype) Error!T {
    if (result_ptr) |good_ptr| return @ptrCast(@alignCast(good_ptr));
    return Error.SDL_null_value;
}
inline fn ptr_cast_or_fail_err(comptime T: type, result_ptr: anytype) Error!T {
    if (result_ptr) |good_ptr| return @ptrCast(@alignCast(good_ptr));
    return Error.SDL_operation_failure;
}
inline fn nonzero_or_null_err(result_id: anytype) Error!@TypeOf(result_id) {
    if (result_id <= 0) return Error.SDL_null_value;
    return result_id;
}
inline fn nonzero_or_fail_err(result_id: anytype) Error!@TypeOf(result_id) {
    if (result_id <= 0) return Error.SDL_operation_failure;
    return result_id;
}
inline fn greater_than_or_equal_to_zero_or_fail_err(result_int: anytype) Error!@TypeOf(result_int) {
    if (result_int < 0) return Error.SDL_operation_failure;
    return result_int;
}
inline fn positive_or_invalid_err(result_int: anytype) Error!@TypeOf(result_int) {
    if (result_int < 0) return Error.SDL_invalid_value;
    return result_int;
}
inline fn to_enum_or_invalid_err(comptime E: type, result_int: anytype) Error!E {
    const E_INFO = @typeInfo(E).@"enum";
    const E_INT = E_INFO.tag_type;
    if (build.mode == .debug or build.mode == .safe) {
        const enum_val: E = @as(E, @fromBackingInt(@intCast(result_int))) catch return Error.SDL_invalid_value;
        return enum_val;
    } else {
        return @as(E, @fromBackingInt(@intCast(@as(E_INT, @intCast(result_int)))));
    }
}
inline fn positive_or_null_err(result_int: anytype) Error!@TypeOf(result_int) {
    if (result_int < 0) return Error.SDL_null_value;
    return result_int;
}
inline fn ok_or_null_err(result: bool) Error!void {
    if (result) return;
    return Error.SDL_null_value;
}
inline fn ok_or_fail_err(result: bool) Error!void {
    if (result) return;
    return Error.SDL_operation_failure;
}
inline fn nonempty_str_or_null_err(result: ?[*:0]u8) Error![*:0]u8 {
    if (result) |ptr| {
        if (ptr[0] != 0) return ptr;
    }
    return Error.SDL_null_value;
}
inline fn nonempty_str_or_fail_err(result: ?[*:0]u8) Error![*:0]u8 {
    if (result) |ptr| {
        if (ptr[0] != 0) return ptr;
    }
    return Error.SDL_operation_failure;
}
inline fn valid_guid_or_null_err(result: C.SDL_GUID) Error!Guid {
    const as_u64s: [2]u64 = @bitCast(result.data);
    const final = as_u64s[0] | as_u64s[1];
    if (final == 0) return Error.SDL_null_value;
    return Guid{ .data = result.data };
}
inline fn nonempty_const_str_or_null_err(result: ?[*:0]const u8) Error![*:0]const u8 {
    if (result) |ptr| {
        if (ptr[0] != 0) return ptr;
    }
    return Error.SDL_null_value;
}
inline fn nonempty_const_str_or_fail_err(result: ?[*:0]const u8) Error![*:0]const u8 {
    if (result) |ptr| {
        if (ptr[0] != 0) return ptr;
    }
    return Error.SDL_operation_failure;
}

pub const Rect = Root.Rect2.define_rect2_type(c_int);
pub const RectU32 = Root.Rect2.define_rect2_type(c_uint);
pub const RectF = Root.Rect2.define_rect2_type(f32);
pub const Vec2i = Root.Vec2.define_vec2_type(c_int);
pub const Vec2u = Root.Vec2.define_vec2_type(c_uint);
pub const Vec2i16 = Root.Vec2.define_vec2_type(i16);
pub const Vec2f = Root.Vec2.define_vec2_type(f32);
pub const Vec3u = Root.Vec3.define_vec3_type(u32);
pub const Color = Root.Color.Color(u8, .RGBA);
pub const FColor = Root.Color.Color(f32, .RGBA);
pub const ColorRGB = Root.Color.Color(u8, .RGB);
pub const FColorRGB = Root.Color.Color(f32, .RGB);
pub const PackedColor = extern struct {
    raw: u32,
};
pub const Nanoseconds = Root.Time.NSecs;
pub const Milliseconds = Root.Time.MSecs;

pub const Video = struct {
    pub fn get_current_video_driver() Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetCurrentVideoDriver());
    }
    pub fn get_num_video_drivers() c_int {
        return C.SDL_GetNumVideoDrivers();
    }
    pub fn get_video_driver(index: c_int) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetVideoDriver(index));
    }

    pub const Props = struct {
        pub const WAYLAND_WL_DISPLAY = Property.new(.POINTER, C.SDL_PROP_GLOBAL_VIDEO_WAYLAND_WL_DISPLAY_POINTER);
    };
};

pub const Hint = struct {
    pub const ALLOW_ALT_TAB_WHILE_GRABBED = "SDL_ALLOW_ALT_TAB_WHILE_GRABBED";
    pub const ANDROID_ALLOW_RECREATE_ACTIVITY = "SDL_ANDROID_ALLOW_RECREATE_ACTIVITY";
    pub const ANDROID_BLOCK_ON_PAUSE = "SDL_ANDROID_BLOCK_ON_PAUSE";
    pub const ANDROID_LOW_LATENCY_AUDIO = "SDL_ANDROID_LOW_LATENCY_AUDIO";
    pub const ANDROID_TRAP_BACK_BUTTON = "SDL_ANDROID_TRAP_BACK_BUTTON";
    pub const APP_ID = "SDL_APP_ID";
    pub const APP_NAME = "SDL_APP_NAME";
    pub const APPLE_TV_CONTROLLER_UI_EVENTS = "SDL_APPLE_TV_CONTROLLER_UI_EVENTS";
    pub const APPLE_TV_REMOTE_ALLOW_ROTATION = "SDL_APPLE_TV_REMOTE_ALLOW_ROTATION";
    pub const AUDIO_ALSA_DEFAULT_DEVICE = "SDL_AUDIO_ALSA_DEFAULT_DEVICE";
    pub const AUDIO_ALSA_DEFAULT_PLAYBACK_DEVICE = "SDL_AUDIO_ALSA_DEFAULT_PLAYBACK_DEVICE";
    pub const AUDIO_ALSA_DEFAULT_RECORDING_DEVICE = "SDL_AUDIO_ALSA_DEFAULT_RECORDING_DEVICE";
    pub const AUDIO_CATEGORY = "SDL_AUDIO_CATEGORY";
    pub const AUDIO_CHANNELS = "SDL_AUDIO_CHANNELS";
    pub const AUDIO_DEVICE_APP_ICON_NAME = "SDL_AUDIO_DEVICE_APP_ICON_NAME";
    pub const AUDIO_DEVICE_SAMPLE_FRAMES = "SDL_AUDIO_DEVICE_SAMPLE_FRAMES";
    pub const AUDIO_DEVICE_STREAM_NAME = "SDL_AUDIO_DEVICE_STREAM_NAME";
    pub const AUDIO_DEVICE_STREAM_ROLE = "SDL_AUDIO_DEVICE_STREAM_ROLE";
    pub const AUDIO_DISK_INPUT_FILE = "SDL_AUDIO_DISK_INPUT_FILE";
    pub const AUDIO_DISK_OUTPUT_FILE = "SDL_AUDIO_DISK_OUTPUT_FILE";
    pub const AUDIO_DISK_TIMESCALE = "SDL_AUDIO_DISK_TIMESCALE";
    pub const AUDIO_DRIVER = "SDL_AUDIO_DRIVER";
    pub const AUDIO_DUMMY_TIMESCALE = "SDL_AUDIO_DUMMY_TIMESCALE";
    pub const AUDIO_FORMAT = "SDL_AUDIO_FORMAT";
    pub const AUDIO_FREQUENCY = "SDL_AUDIO_FREQUENCY";
    pub const AUDIO_INCLUDE_MONITORS = "SDL_AUDIO_INCLUDE_MONITORS";
    pub const AUTO_UPDATE_JOYSTICKS = "SDL_AUTO_UPDATE_JOYSTICKS";
    pub const AUTO_UPDATE_SENSORS = "SDL_AUTO_UPDATE_SENSORS";
    pub const BMP_SAVE_LEGACY_FORMAT = "SDL_BMP_SAVE_LEGACY_FORMAT";
    pub const CAMERA_DRIVER = "SDL_CAMERA_DRIVER";
    pub const CPU_FEATURE_MASK = "SDL_CPU_FEATURE_MASK";
    pub const JOYSTICK_DIRECTINPUT = "SDL_JOYSTICK_DIRECTINPUT";
    pub const FILE_DIALOG_DRIVER = "SDL_FILE_DIALOG_DRIVER";
    pub const DISPLAY_USABLE_BOUNDS = "SDL_DISPLAY_USABLE_BOUNDS";
    pub const EMSCRIPTEN_ASYNCIFY = "SDL_EMSCRIPTEN_ASYNCIFY";
    pub const EMSCRIPTEN_CANVAS_SELECTOR = "SDL_EMSCRIPTEN_CANVAS_SELECTOR";
    pub const EMSCRIPTEN_KEYBOARD_ELEMENT = "SDL_EMSCRIPTEN_KEYBOARD_ELEMENT";
    pub const ENABLE_SCREEN_KEYBOARD = "SDL_ENABLE_SCREEN_KEYBOARD";
    pub const EVDEV_DEVICES = "SDL_EVDEV_DEVICES";
    pub const EVENT_LOGGING = "SDL_EVENT_LOGGING";
    pub const FORCE_RAISEWINDOW = "SDL_FORCE_RAISEWINDOW";
    pub const FRAMEBUFFER_ACCELERATION = "SDL_FRAMEBUFFER_ACCELERATION";
    pub const GAMECONTROLLERCONFIG = "SDL_GAMECONTROLLERCONFIG";
    pub const GAMECONTROLLERCONFIG_FILE = "SDL_GAMECONTROLLERCONFIG_FILE";
    pub const GAMECONTROLLERTYPE = "SDL_GAMECONTROLLERTYPE";
    pub const GAMECONTROLLER_IGNORE_DEVICES = "SDL_GAMECONTROLLER_IGNORE_DEVICES";
    pub const GAMECONTROLLER_IGNORE_DEVICES_EXCEPT = "SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT";
    pub const GAMECONTROLLER_SENSOR_FUSION = "SDL_GAMECONTROLLER_SENSOR_FUSION";
    pub const GDK_TEXTINPUT_DEFAULT_TEXT = "SDL_GDK_TEXTINPUT_DEFAULT_TEXT";
    pub const GDK_TEXTINPUT_DESCRIPTION = "SDL_GDK_TEXTINPUT_DESCRIPTION";
    pub const GDK_TEXTINPUT_MAX_LENGTH = "SDL_GDK_TEXTINPUT_MAX_LENGTH";
    pub const GDK_TEXTINPUT_SCOPE = "SDL_GDK_TEXTINPUT_SCOPE";
    pub const GDK_TEXTINPUT_TITLE = "SDL_GDK_TEXTINPUT_TITLE";
    pub const HIDAPI_LIBUSB = "SDL_HIDAPI_LIBUSB";
    pub const HIDAPI_LIBUSB_WHITELIST = "SDL_HIDAPI_LIBUSB_WHITELIST";
    pub const HIDAPI_UDEV = "SDL_HIDAPI_UDEV";
    pub const GpuDRIVER = "SDL_GPU_DRIVER";
    pub const HIDAPI_ENUMERATE_ONLY_CONTROLLERS = "SDL_HIDAPI_ENUMERATE_ONLY_CONTROLLERS";
    pub const HIDAPI_IGNORE_DEVICES = "SDL_HIDAPI_IGNORE_DEVICES";
    pub const IME_IMPLEMENTED_UI = "SDL_IME_IMPLEMENTED_UI";
    pub const IOS_HIDE_HOME_INDICATOR = "SDL_IOS_HIDE_HOME_INDICATOR";
    pub const JOYSTICK_ALLOW_BACKGROUND_EVENTS = "SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS";
    pub const JOYSTICK_ARCADESTICK_DEVICES = "SDL_JOYSTICK_ARCADESTICK_DEVICES";
    pub const JOYSTICK_ARCADESTICK_DEVICES_EXCLUDED = "SDL_JOYSTICK_ARCADESTICK_DEVICES_EXCLUDED";
    pub const JOYSTICK_BLACKLIST_DEVICES = "SDL_JOYSTICK_BLACKLIST_DEVICES";
    pub const JOYSTICK_BLACKLIST_DEVICES_EXCLUDED = "SDL_JOYSTICK_BLACKLIST_DEVICES_EXCLUDED";
    pub const JOYSTICK_DEVICE = "SDL_JOYSTICK_DEVICE";
    pub const JOYSTICK_ENHANCED_REPORTS = "SDL_JOYSTICK_ENHANCED_REPORTS";
    pub const JOYSTICK_FLIGHTSTICK_DEVICES = "SDL_JOYSTICK_FLIGHTSTICK_DEVICES";
    pub const JOYSTICK_FLIGHTSTICK_DEVICES_EXCLUDED = "SDL_JOYSTICK_FLIGHTSTICK_DEVICES_EXCLUDED";
    pub const JOYSTICK_GAMEINPUT = "SDL_JOYSTICK_GAMEINPUT";
    pub const JOYSTICK_GAMECUBE_DEVICES = "SDL_JOYSTICK_GAMECUBE_DEVICES";
    pub const JOYSTICK_GAMECUBE_DEVICES_EXCLUDED = "SDL_JOYSTICK_GAMECUBE_DEVICES_EXCLUDED";
    pub const JOYSTICK_HIDAPI = "SDL_JOYSTICK_HIDAPI";
    pub const JOYSTICK_HIDAPI_COMBINE_JOY_CONS = "SDL_JOYSTICK_HIDAPI_COMBINE_JOY_CONS";
    pub const JOYSTICK_HIDAPI_GAMECUBE = "SDL_JOYSTICK_HIDAPI_GAMECUBE";
    pub const JOYSTICK_HIDAPI_GAMECUBE_RUMBLE_BRAKE = "SDL_JOYSTICK_HIDAPI_GAMECUBE_RUMBLE_BRAKE";
    pub const JOYSTICK_HIDAPI_JOY_CONS = "SDL_JOYSTICK_HIDAPI_JOY_CONS";
    pub const JOYSTICK_HIDAPI_JOYCON_HOME_LED = "SDL_JOYSTICK_HIDAPI_JOYCON_HOME_LED";
    pub const JOYSTICK_HIDAPI_LUNA = "SDL_JOYSTICK_HIDAPI_LUNA";
    pub const JOYSTICK_HIDAPI_NINTENDO_CLASSIC = "SDL_JOYSTICK_HIDAPI_NINTENDO_CLASSIC";
    pub const JOYSTICK_HIDAPI_PS3 = "SDL_JOYSTICK_HIDAPI_PS3";
    pub const JOYSTICK_HIDAPI_PS3_SIXAXIS_DRIVER = "SDL_JOYSTICK_HIDAPI_PS3_SIXAXIS_DRIVER";
    pub const JOYSTICK_HIDAPI_PS4 = "SDL_JOYSTICK_HIDAPI_PS4";
    pub const JOYSTICK_HIDAPI_PS4_REPORT_INTERVAL = "SDL_JOYSTICK_HIDAPI_PS4_REPORT_INTERVAL";
    pub const JOYSTICK_HIDAPI_PS5 = "SDL_JOYSTICK_HIDAPI_PS5";
    pub const JOYSTICK_HIDAPI_PS5_PLAYER_LED = "SDL_JOYSTICK_HIDAPI_PS5_PLAYER_LED";
    pub const JOYSTICK_HIDAPI_SHIELD = "SDL_JOYSTICK_HIDAPI_SHIELD";
    pub const JOYSTICK_HIDAPI_STADIA = "SDL_JOYSTICK_HIDAPI_STADIA";
    pub const JOYSTICK_HIDAPI_STEAM = "SDL_JOYSTICK_HIDAPI_STEAM";
    pub const JOYSTICK_HIDAPI_STEAM_HOME_LED = "SDL_JOYSTICK_HIDAPI_STEAM_HOME_LED";
    pub const JOYSTICK_HIDAPI_STEAMDECK = "SDL_JOYSTICK_HIDAPI_STEAMDECK";
    pub const JOYSTICK_HIDAPI_STEAM_HORI = "SDL_JOYSTICK_HIDAPI_STEAM_HORI";
    pub const JOYSTICK_HIDAPI_SWITCH = "SDL_JOYSTICK_HIDAPI_SWITCH";
    pub const JOYSTICK_HIDAPI_SWITCH_HOME_LED = "SDL_JOYSTICK_HIDAPI_SWITCH_HOME_LED";
    pub const JOYSTICK_HIDAPI_SWITCH_PLAYER_LED = "SDL_JOYSTICK_HIDAPI_SWITCH_PLAYER_LED";
    pub const JOYSTICK_HIDAPI_VERTICAL_JOY_CONS = "SDL_JOYSTICK_HIDAPI_VERTICAL_JOY_CONS";
    pub const JOYSTICK_HIDAPI_WII = "SDL_JOYSTICK_HIDAPI_WII";
    pub const JOYSTICK_HIDAPI_WII_PLAYER_LED = "SDL_JOYSTICK_HIDAPI_WII_PLAYER_LED";
    pub const JOYSTICK_HIDAPI_XBOX = "SDL_JOYSTICK_HIDAPI_XBOX";
    pub const JOYSTICK_HIDAPI_XBOX_360 = "SDL_JOYSTICK_HIDAPI_XBOX_360";
    pub const JOYSTICK_HIDAPI_XBOX_360_PLAYER_LED = "SDL_JOYSTICK_HIDAPI_XBOX_360_PLAYER_LED";
    pub const JOYSTICK_HIDAPI_XBOX_360_WIRELESS = "SDL_JOYSTICK_HIDAPI_XBOX_360_WIRELESS";
    pub const JOYSTICK_HIDAPI_XBOX_ONE = "SDL_JOYSTICK_HIDAPI_XBOX_ONE";
    pub const JOYSTICK_HIDAPI_XBOX_ONE_HOME_LED = "SDL_JOYSTICK_HIDAPI_XBOX_ONE_HOME_LED";
    pub const JOYSTICK_IOKIT = "SDL_JOYSTICK_IOKIT";
    pub const JOYSTICK_LINUX_CLASSIC = "SDL_JOYSTICK_LINUX_CLASSIC";
    pub const JOYSTICK_LINUX_DEADZONES = "SDL_JOYSTICK_LINUX_DEADZONES";
    pub const JOYSTICK_LINUX_DIGITAL_HATS = "SDL_JOYSTICK_LINUX_DIGITAL_HATS";
    pub const JOYSTICK_LINUX_HAT_DEADZONES = "SDL_JOYSTICK_LINUX_HAT_DEADZONES";
    pub const JOYSTICK_MFI = "SDL_JOYSTICK_MFI";
    pub const JOYSTICK_RAWINPUT = "SDL_JOYSTICK_RAWINPUT";
    pub const JOYSTICK_RAWINPUT_CORRELATE_XINPUT = "SDL_JOYSTICK_RAWINPUT_CORRELATE_XINPUT";
    pub const JOYSTICK_ROG_CHAKRAM = "SDL_JOYSTICK_ROG_CHAKRAM";
    pub const JOYSTICK_THREAD = "SDL_JOYSTICK_THREAD";
    pub const JOYSTICK_THROTTLE_DEVICES = "SDL_JOYSTICK_THROTTLE_DEVICES";
    pub const JOYSTICK_THROTTLE_DEVICES_EXCLUDED = "SDL_JOYSTICK_THROTTLE_DEVICES_EXCLUDED";
    pub const JOYSTICK_WGI = "SDL_JOYSTICK_WGI";
    pub const JOYSTICK_WHEEL_DEVICES = "SDL_JOYSTICK_WHEEL_DEVICES";
    pub const JOYSTICK_WHEEL_DEVICES_EXCLUDED = "SDL_JOYSTICK_WHEEL_DEVICES_EXCLUDED";
    pub const JOYSTICK_ZERO_CENTERED_DEVICES = "SDL_JOYSTICK_ZERO_CENTERED_DEVICES";
    pub const JOYSTICK_HAPTIC_AXES = "SDL_JOYSTICK_HAPTIC_AXES";
    pub const KEYCODE_OPTIONS = "SDL_KEYCODE_OPTIONS";
    pub const KMSDRM_DEVICE_INDEX = "SDL_KMSDRM_DEVICE_INDEX";
    pub const KMSDRM_REQUIRE_DRM_MASTER = "SDL_KMSDRM_REQUIRE_DRM_MASTER";
    pub const LOGGING = "SDL_LOGGING";
    pub const MAC_BACKGROUND_APP = "SDL_MAC_BACKGROUND_APP";
    pub const MAC_CTRL_CLICK_EMULATE_RIGHT_CLICK = "SDL_MAC_CTRL_CLICK_EMULATE_RIGHT_CLICK";
    pub const MAC_OPENGL_ASYNC_DISPATCH = "SDL_MAC_OPENGL_ASYNC_DISPATCH";
    pub const MAC_OPTION_AS_ALT = "SDL_MAC_OPTION_AS_ALT";
    pub const MAC_SCROLL_MOMENTUM = "SDL_MAC_SCROLL_MOMENTUM";
    pub const MAIN_CALLBACK_RATE = "SDL_MAIN_CALLBACK_RATE";
    pub const MOUSE_AUTO_CAPTURE = "SDL_MOUSE_AUTO_CAPTURE";
    pub const MOUSE_DOUBLE_CLICK_RADIUS = "SDL_MOUSE_DOUBLE_CLICK_RADIUS";
    pub const MOUSE_DOUBLE_CLICK_TIME = "SDL_MOUSE_DOUBLE_CLICK_TIME";
    pub const MOUSE_DEFAULT_SYSTEM_CURSOR = "SDL_MOUSE_DEFAULT_SYSTEM_CURSOR";
    pub const MOUSE_EMULATE_WARP_WITH_RELATIVE = "SDL_MOUSE_EMULATE_WARP_WITH_RELATIVE";
    pub const MOUSE_FOCUS_CLICKTHROUGH = "SDL_MOUSE_FOCUS_CLICKTHROUGH";
    pub const MOUSE_NORMAL_SPEED_SCALE = "SDL_MOUSE_NORMAL_SPEED_SCALE";
    pub const MOUSE_RELATIVE_MODE_CENTER = "SDL_MOUSE_RELATIVE_MODE_CENTER";
    pub const MOUSE_RELATIVE_SPEED_SCALE = "SDL_MOUSE_RELATIVE_SPEED_SCALE";
    pub const MOUSE_RELATIVE_SYSTEM_SCALE = "SDL_MOUSE_RELATIVE_SYSTEM_SCALE";
    pub const MOUSE_RELATIVE_WARP_MOTION = "SDL_MOUSE_RELATIVE_WARP_MOTION";
    pub const MOUSE_RELATIVE_CURSOR_VISIBLE = "SDL_MOUSE_RELATIVE_CURSOR_VISIBLE";
    pub const MOUSE_TOUCH_EVENTS = "SDL_MOUSE_TOUCH_EVENTS";
    pub const MUTE_CONSOLE_KEYBOARD = "SDL_MUTE_CONSOLE_KEYBOARD";
    pub const NO_SIGNAL_HANDLERS = "SDL_NO_SIGNAL_HANDLERS";
    pub const OPENGL_LIBRARY = "SDL_OPENGL_LIBRARY";
    pub const EglLIBRARY = "SDL_EGL_LIBRARY";
    pub const OPENGL_ES_DRIVER = "SDL_OPENGL_ES_DRIVER";
    pub const OPENVR_LIBRARY = "SDL_OPENVR_LIBRARY";
    pub const ORIENTATIONS = "SDL_ORIENTATIONS";
    pub const POLL_SENTINEL = "SDL_POLL_SENTINEL";
    pub const PREFERRED_LOCALES = "SDL_PREFERRED_LOCALES";
    pub const QUIT_ON_LAST_WINDOW_CLOSE = "SDL_QUIT_ON_LAST_WINDOW_CLOSE";
    pub const RENDER_DIRECT3D_THREADSAFE = "SDL_RENDER_DIRECT3D_THREADSAFE";
    pub const RENDER_DIRECT3D11_DEBUG = "SDL_RENDER_DIRECT3D11_DEBUG";
    pub const RENDER_VULKAN_DEBUG = "SDL_RENDER_VULKAN_DEBUG";
    pub const RENDER_GPU_DEBUG = "SDL_RENDER_GPU_DEBUG";
    pub const RENDER_GPU_LOW_POWER = "SDL_RENDER_GPU_LOW_POWER";
    pub const RENDER_DRIVER = "SDL_RENDER_DRIVER";
    pub const RENDER_LINE_METHOD = "SDL_RENDER_LINE_METHOD";
    pub const RENDER_METAL_PREFER_LOW_POWER_DEVICE = "SDL_RENDER_METAL_PREFER_LOW_POWER_DEVICE";
    pub const RENDER_VSYNC = "SDL_RENDER_VSYNC";
    pub const RETURN_KEY_HIDES_IME = "SDL_RETURN_KEY_HIDES_IME";
    pub const ROG_GAMEPAD_MICE = "SDL_ROG_GAMEPAD_MICE";
    pub const ROG_GAMEPAD_MICE_EXCLUDED = "SDL_ROG_GAMEPAD_MICE_EXCLUDED";
    pub const RPI_VIDEO_LAYER = "SDL_RPI_VIDEO_LAYER";
    pub const SCREENSAVER_INHIBIT_ACTIVITY_NAME = "SDL_SCREENSAVER_INHIBIT_ACTIVITY_NAME";
    pub const SHUTDOWN_DBUS_ON_QUIT = "SDL_SHUTDOWN_DBUS_ON_QUIT";
    pub const STORAGE_TITLE_DRIVER = "SDL_STORAGE_TITLE_DRIVER";
    pub const STORAGE_USER_DRIVER = "SDL_STORAGE_USER_DRIVER";
    pub const THREAD_FORCE_REALTIME_TIME_CRITICAL = "SDL_THREAD_FORCE_REALTIME_TIME_CRITICAL";
    pub const THREAD_PRIORITY_POLICY = "SDL_THREAD_PRIORITY_POLICY";
    pub const TIMER_RESOLUTION = "SDL_TIMER_RESOLUTION";
    pub const TOUCH_MOUSE_EVENTS = "SDL_TOUCH_MOUSE_EVENTS";
    pub const TRACKPAD_IS_TOUCH_ONLY = "SDL_TRACKPAD_IS_TOUCH_ONLY";
    pub const TV_REMOTE_AS_JOYSTICK = "SDL_TV_REMOTE_AS_JOYSTICK";
    pub const VIDEO_ALLOW_SCREENSAVER = "SDL_VIDEO_ALLOW_SCREENSAVER";
    pub const VIDEO_DISPLAY_PRIORITY = "SDL_VIDEO_DISPLAY_PRIORITY";
    pub const VIDEO_DOUBLE_BUFFER = "SDL_VIDEO_DOUBLE_BUFFER";
    pub const VIDEO_DRIVER = "SDL_VIDEO_DRIVER";
    pub const VIDEO_DUMMY_SAVE_FRAMES = "SDL_VIDEO_DUMMY_SAVE_FRAMES";
    pub const VIDEO_EGL_ALLOW_GETDISPLAY_FALLBACK = "SDL_VIDEO_EGL_ALLOW_GETDISPLAY_FALLBACK";
    pub const VIDEO_FORCE_EGL = "SDL_VIDEO_FORCE_EGL";
    pub const VIDEO_MAC_FULLSCREEN_SPACES = "SDL_VIDEO_MAC_FULLSCREEN_SPACES";
    pub const VIDEO_MAC_FULLSCREEN_MENU_VISIBILITY = "SDL_VIDEO_MAC_FULLSCREEN_MENU_VISIBILITY";
    pub const VIDEO_MINIMIZE_ON_FOCUS_LOSS = "SDL_VIDEO_MINIMIZE_ON_FOCUS_LOSS";
    pub const VIDEO_OFFSCREEN_SAVE_FRAMES = "SDL_VIDEO_OFFSCREEN_SAVE_FRAMES";
    pub const VIDEO_SYNC_WINDOW_OPERATIONS = "SDL_VIDEO_SYNC_WINDOW_OPERATIONS";
    pub const VIDEO_WAYLAND_ALLOW_LIBDECOR = "SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR";
    pub const VIDEO_WAYLAND_MODE_EMULATION = "SDL_VIDEO_WAYLAND_MODE_EMULATION";
    pub const VIDEO_WAYLAND_MODE_SCALING = "SDL_VIDEO_WAYLAND_MODE_SCALING";
    pub const VIDEO_WAYLAND_PREFER_LIBDECOR = "SDL_VIDEO_WAYLAND_PREFER_LIBDECOR";
    pub const VIDEO_WAYLAND_SCALE_TO_DISPLAY = "SDL_VIDEO_WAYLAND_SCALE_TO_DISPLAY";
    pub const VIDEO_WIN_D3DCOMPILER = "SDL_VIDEO_WIN_D3DCOMPILER";
    pub const VIDEO_X11_EXTERNAL_WINDOW_INPUT = "SDL_VIDEO_X11_EXTERNAL_WINDOW_INPUT";
    pub const VIDEO_X11_NET_WM_BYPASS_COMPOSITOR = "SDL_VIDEO_X11_NET_WM_BYPASS_COMPOSITOR";
    pub const VIDEO_X11_NET_WM_PING = "SDL_VIDEO_X11_NET_WM_PING";
    pub const VIDEO_X11_NODIRECTCOLOR = "SDL_VIDEO_X11_NODIRECTCOLOR";
    pub const VIDEO_X11_SCALING_FACTOR = "SDL_VIDEO_X11_SCALING_FACTOR";
    pub const VIDEO_X11_VISUALID = "SDL_VIDEO_X11_VISUALID";
    pub const VIDEO_X11_WINDOW_VISUALID = "SDL_VIDEO_X11_WINDOW_VISUALID";
    pub const VIDEO_X11_XRANDR = "SDL_VIDEO_X11_XRANDR";
    pub const VITA_ENABLE_BACK_TOUCH = "SDL_VITA_ENABLE_BACK_TOUCH";
    pub const VITA_ENABLE_FRONT_TOUCH = "SDL_VITA_ENABLE_FRONT_TOUCH";
    pub const VITA_MODULE_PATH = "SDL_VITA_MODULE_PATH";
    pub const VITA_PVR_INIT = "SDL_VITA_PVR_INIT";
    pub const VITA_RESOLUTION = "SDL_VITA_RESOLUTION";
    pub const VITA_PVR_OPENGL = "SDL_VITA_PVR_OPENGL";
    pub const VITA_TOUCH_MOUSE_DEVICE = "SDL_VITA_TOUCH_MOUSE_DEVICE";
    pub const VULKAN_DISPLAY = "SDL_VULKAN_DISPLAY";
    pub const VULKAN_LIBRARY = "SDL_VULKAN_LIBRARY";
    pub const WAVE_FACT_CHUNK = "SDL_WAVE_FACT_CHUNK";
    pub const WAVE_CHUNK_LIMIT = "SDL_WAVE_CHUNK_LIMIT";
    pub const WAVE_RIFF_CHUNK_SIZE = "SDL_WAVE_RIFF_CHUNK_SIZE";
    pub const WAVE_TRUNCATION = "SDL_WAVE_TRUNCATION";
    pub const WINDOW_ACTIVATE_WHEN_RAISED = "SDL_WINDOW_ACTIVATE_WHEN_RAISED";
    pub const WINDOW_ACTIVATE_WHEN_SHOWN = "SDL_WINDOW_ACTIVATE_WHEN_SHOWN";
    pub const WINDOW_ALLOW_TOPMOST = "SDL_WINDOW_ALLOW_TOPMOST";
    pub const WINDOW_FRAME_USABLE_WHILE_CURSOR_HIDDEN = "SDL_WINDOW_FRAME_USABLE_WHILE_CURSOR_HIDDEN";
    pub const WINDOWS_CLOSE_ON_ALT_F4 = "SDL_WINDOWS_CLOSE_ON_ALT_F4";
    pub const WINDOWS_ENABLE_MENU_MNEMONICS = "SDL_WINDOWS_ENABLE_MENU_MNEMONICS";
    pub const WINDOWS_ENABLE_MESSAGELOOP = "SDL_WINDOWS_ENABLE_MESSAGELOOP";
    pub const WINDOWS_GAMEINPUT = "SDL_WINDOWS_GAMEINPUT";
    pub const WINDOWS_RAW_KEYBOARD = "SDL_WINDOWS_RAW_KEYBOARD";
    pub const WINDOWS_FORCE_SEMAPHORE_KERNEL = "SDL_WINDOWS_FORCE_SEMAPHORE_KERNEL";
    pub const WINDOWS_INTRESOURCE_ICON = "SDL_WINDOWS_INTRESOURCE_ICON";
    pub const WINDOWS_INTRESOURCE_ICON_SMALL = "SDL_WINDOWS_INTRESOURCE_ICON_SMALL";
    pub const WINDOWS_USE_D3D9EX = "SDL_WINDOWS_USE_D3D9EX";
    pub const WINDOWS_ERASE_BACKGROUND_MODE = "SDL_WINDOWS_ERASE_BACKGROUND_MODE";
    pub const X11FORCE_OVERRIDE_REDIRECT = "SDL_X11_FORCE_OVERRIDE_REDIRECT";
    pub const X11WINDOW_TYPE = "SDL_X11_WINDOW_TYPE";
    pub const X11XCB_LIBRARY = "SDL_X11_XCB_LIBRARY";
    pub const XINPUT_ENABLED = "SDL_XINPUT_ENABLED";
    pub const ASSERT = "SDL_ASSERT";
    pub const PEN_MOUSE_EVENTS = "SDL_PEN_MOUSE_EVENTS";
    pub const PEN_TOUCH_EVENTS = "SDL_PEN_TOUCH_EVENTS";
};

pub const SeekRelativeTo = enum(C.SDL_IOWhence) {
    RELATIVE_TO_START = C.SDL_IO_SEEK_SET,
    RELATIVE_TO_CURRENT = C.SDL_IO_SEEK_CUR,
    RELATIVE_TO_END = C.SDL_IO_SEEK_END,

    pub const to_c = c_enum_conversions(SeekRelativeTo, C.SDL_IOWhence).to_c;
    pub const from_c = c_enum_conversions(SeekRelativeTo, C.SDL_IOWhence).from_c;
};

pub const IoStatus = enum(C.SDL_IOStatus) {
    READY = C.SDL_IO_STATUS_READY,
    ERROR = C.SDL_IO_STATUS_ERROR,
    EOF = C.SDL_IO_STATUS_EOF,
    NOT_READY = C.SDL_IO_STATUS_NOT_READY,
    READONLY = C.SDL_IO_STATUS_READONLY,
    WRITEONLY = C.SDL_IO_STATUS_WRITEONLY,

    pub const to_c = c_enum_conversions(IoStatus, C.SDL_IOStatus).to_c;
    pub const from_c = c_enum_conversions(IoStatus, C.SDL_IOStatus).from_c;
};

pub const IoStreamInterface = extern struct {
    version: u32 = 0,
    size: ?*const fn (userdata: ?*anyopaque) callconv(.c) i64 = null,
    seek: ?*const fn (userdata: ?*anyopaque, offset: i64, relative_to: SeekRelativeTo) callconv(.c) i64 = null,
    read_from_stream_into_ptr: ?*const fn (userdata: ?*anyopaque, ptr: ?[*]u8, read_len: usize, read_result_var: *IoStatus) callconv(.c) usize = null,
    write_from_ptr_into_stream: ?*const fn (userdata: ?*anyopaque, ptr: ?[*]const u8, write_len: usize, write_result_var: *IoStatus) callconv(.c) usize = null,
    flush: ?*const fn (userdata: ?*anyopaque, flush_result_var: *IoStatus) callconv(.c) bool = null,
    close: ?*const fn (userdata: ?*anyopaque) callconv(.c) bool = null,
};

pub const IoVarArgsList = extern struct {
    gp_offset: c_uint = 0,
    fp_offset: c_uint = 0,
    overflow_arg_area: ?*anyopaque = null,
    reg_save_area: ?*anyopaque = null,
};

pub const IoFile = struct {
    data: [:0]const u8 = "",

    pub fn load(path: [*:0]const u8) Error!IoFile {
        var len: usize = 0;
        const ptr = try ptr_cast_or_null_err([*:0]u8, C.SDL_LoadFile(path, &len));
        return IoFile{ .data = ptr[0..len :0] };
    }

    pub fn save(self: IoFile, path: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SaveFile(path, self.data.ptr, self.data.len));
    }

    pub fn save_and_free(self: IoFile, path: [*:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_SaveFile(path, self.data.ptr, self.data.len));
        Mem.free(@constCast(self.data.ptr));
    }

    pub fn from_buffer(buf: [:0]const u8) IoFile {
        return IoFile{ .data = buf };
    }

    pub fn free(self: IoFile) void {
        Mem.free(@constCast(self.data.ptr));
    }
};

pub const IoStream = opaque {
    inline fn to_c(self: *IoStream) *C.SDL_IOStream {
        return @ptrCast(@alignCast(self));
    }

    pub fn from_file(file_path: [:0]const u8, mode: IoMode) Error!*IoStream {
        return ptr_cast_or_null_err(*IoStream, C.SDL_IOFromFile(file_path.ptr, mode.to_c()));
    }
    pub fn from_mem(mem: [:0]u8) Error!*IoStream {
        return ptr_cast_or_null_err(*IoStream, C.SDL_IOFromMem(mem.ptr, @intCast(mem.len)));
    }
    pub fn from_const_mem(mem: [:0]const u8) Error!*IoStream {
        return ptr_cast_or_null_err(*IoStream, C.SDL_IOFromConstMem(mem.ptr, @intCast(mem.len)));
    }
    pub fn from_heap_allocation() Error!*IoStream {
        return ptr_cast_or_null_err(*IoStream, C.SDL_IOFromDynamicMem());
    }
    pub fn from_custom_interface(iface: *IoStreamInterface, userdata: ?*anyopaque) Error!*IoStream {
        return ptr_cast_or_fail_err(*IoStream, C.SDL_OpenIO(@ptrCast(@alignCast(iface)), userdata));
    }
    pub fn close(self: *IoStream) Error!void {
        return ok_or_fail_err(C.SDL_CloseIO(self.to_c()));
    }
    pub fn get_properties(self: *IoStream) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetIOProperties(self.to_c())) };
    }
    pub fn get_status(self: *IoStream) IoStatus {
        return @fromBackingInt(@intCast(C.SDL_GetIOStatus(self.to_c())));
    }
    pub fn get_size(self: *IoStream) i64 {
        return C.SDL_GetIOSize(self.to_c());
    }
    pub fn seek(self: *IoStream, offset: i64, relative_to: SeekRelativeTo) Error!i64 {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_SeekIO(self.to_c(), offset, relative_to.to_c()));
    }
    pub fn current_offset(self: *IoStream) Error!i64 {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_TellIO(self.to_c()));
    }
    pub fn read_from_stream_into_ptr(self: *IoStream, dst_ptr: [*]u8, read_len: usize) Error!usize {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_ReadIO(self.to_c(), dst_ptr, read_len));
    }
    pub fn write_from_ptr_into_stream(self: *IoStream, src_ptr: [*]const u8, write_len: usize) Error!usize {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_WriteIO(self.to_c(), src_ptr, write_len));
    }
    pub fn c_printf(self: *IoStream, fmt: [*:0]const u8, args: anytype) Error!usize {
        return nonzero_or_fail_err(@call(.auto, C.SDL_IOprintf, .{ self.to_c(), fmt } ++ args));
    }
    pub fn flush(self: *IoStream) Error!void {
        return ok_or_fail_err(C.SDL_FlushIO(self.to_c()));
    }
    pub fn load_file_from_stream(self: *IoStream, close_stream: bool) Error!IoFile {
        var len: usize = 0;
        const ptr = try ptr_cast_or_null_err([*:0]u8, C.SDL_LoadFile_IO(self.to_c(), &len, close_stream));
        return IoFile{ .data = ptr[0..len :0] };
    }
    pub fn save_file_into_stream(self: *IoStream, file: IoFile, close_stream: bool) Error!void {
        return ok_or_fail_err(C.SDL_SaveFile_IO(self.to_c(), file.data.ptr, file.data.len, close_stream));
    }
    pub fn read_u8(self: *IoStream) Error!u8 {
        var val: u8 = 0;
        try ok_or_fail_err(C.SDL_ReadU8(self.to_c(), &val));
        return val;
    }
    pub fn read_i8(self: *IoStream) Error!i8 {
        var val: i8 = 0;
        try ok_or_fail_err(C.SDL_ReadS8(self.to_c(), &val));
        return val;
    }
    pub fn read_u16_le(self: *IoStream) Error!u16 {
        var val: u16 = 0;
        try ok_or_fail_err(C.SDL_ReadU16LE(self.to_c(), &val));
        return val;
    }
    pub fn read_i16_le(self: *IoStream) Error!i16 {
        var val: i16 = 0;
        try ok_or_fail_err(C.SDL_ReadS16LE(self.to_c(), &val));
        return val;
    }
    pub fn read_u16_be(self: *IoStream) Error!u16 {
        var val: u16 = 0;
        try ok_or_fail_err(C.SDL_ReadU16BE(self.to_c(), &val));
        return val;
    }
    pub fn read_i16_be(self: *IoStream) Error!i16 {
        var val: i16 = 0;
        try ok_or_fail_err(C.SDL_ReadS16BE(self.to_c(), &val));
        return val;
    }
    pub fn read_u32_le(self: *IoStream) Error!u32 {
        var val: u32 = 0;
        try ok_or_fail_err(C.SDL_ReadU32LE(self.to_c(), &val));
        return val;
    }
    pub fn read_i32_le(self: *IoStream) Error!i32 {
        var val: i32 = 0;
        try ok_or_fail_err(C.SDL_ReadS32LE(self.to_c(), &val));
        return val;
    }
    pub fn read_u32_be(self: *IoStream) Error!u32 {
        var val: u32 = 0;
        try ok_or_fail_err(C.SDL_ReadU32BE(self.to_c(), &val));
        return val;
    }
    pub fn read_i32_be(self: *IoStream) Error!i32 {
        var val: i32 = 0;
        try ok_or_fail_err(C.SDL_ReadS32BE(self.to_c(), &val));
        return val;
    }
    pub fn read_u64_le(self: *IoStream) Error!u64 {
        var val: u64 = 0;
        try ok_or_fail_err(C.SDL_ReadU64LE(self.to_c(), &val));
        return val;
    }
    pub fn read_i64_le(self: *IoStream) Error!i64 {
        var val: i64 = 0;
        try ok_or_fail_err(C.SDL_ReadS64LE(self.to_c(), &val));
        return val;
    }
    pub fn read_u64_be(self: *IoStream) Error!u64 {
        var val: u64 = 0;
        try ok_or_fail_err(C.SDL_ReadU64BE(self.to_c(), &val));
        return val;
    }
    pub fn read_i64_be(self: *IoStream) Error!i64 {
        var val: i64 = 0;
        try ok_or_fail_err(C.SDL_ReadS64BE(self.to_c(), &val));
        return val;
    }
    pub fn write_u8(self: *IoStream, val: u8) Error!void {
        return ok_or_fail_err(C.SDL_WriteU8(self.to_c(), val));
    }
    pub fn write_i8(self: *IoStream, val: i8) Error!void {
        return ok_or_fail_err(C.SDL_WriteS8(self.to_c(), val));
    }
    pub fn write_u16_le(self: *IoStream, val: u16) Error!void {
        return ok_or_fail_err(C.SDL_WriteU16LE(self.to_c(), val));
    }
    pub fn write_i16_le(self: *IoStream, val: i16) Error!void {
        return ok_or_fail_err(C.SDL_WriteS16LE(self.to_c(), val));
    }
    pub fn write_u16_be(self: *IoStream, val: u16) Error!void {
        return ok_or_fail_err(C.SDL_WriteU16BE(self.to_c(), val));
    }
    pub fn write_i16_be(self: *IoStream, val: i16) Error!void {
        return ok_or_fail_err(C.SDL_WriteS16BE(self.to_c(), val));
    }
    pub fn write_u32_le(self: *IoStream, val: u32) Error!void {
        return ok_or_fail_err(C.SDL_WriteU32LE(self.to_c(), val));
    }
    pub fn write_i32_le(self: *IoStream, val: i32) Error!void {
        return ok_or_fail_err(C.SDL_WriteS32LE(self.to_c(), val));
    }
    pub fn write_u32_be(self: *IoStream, val: u32) Error!void {
        return ok_or_fail_err(C.SDL_WriteU32BE(self.to_c(), val));
    }
    pub fn write_i32_be(self: *IoStream, val: i32) Error!void {
        return ok_or_fail_err(C.SDL_WriteS32BE(self.to_c(), val));
    }
    pub fn write_u64_le(self: *IoStream, val: u64) Error!void {
        return ok_or_fail_err(C.SDL_WriteU64LE(self.to_c(), val));
    }
    pub fn write_i64_le(self: *IoStream, val: i64) Error!void {
        return ok_or_fail_err(C.SDL_WriteS64LE(self.to_c(), val));
    }
    pub fn write_u64_be(self: *IoStream, val: u64) Error!void {
        return ok_or_fail_err(C.SDL_WriteU64BE(self.to_c(), val));
    }
    pub fn write_i64_be(self: *IoStream, val: i64) Error!void {
        return ok_or_fail_err(C.SDL_WriteS64BE(self.to_c(), val));
    }
    pub fn save_bmp_to_new_surface(self: *IoStream, close_stream: bool) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadBMP_IO(self.to_c(), close_stream));
    }
    pub fn load_bmp_from_surface(self: *IoStream, surface: *Surface, close_stream: bool) Error!void {
        return ok_or_fail_err(C.SDL_SaveBMP_IO(surface.to_c_ptr(), self.to_c(), close_stream));
    }
    pub fn load_wav(self: *IoStream, close_stream: bool) Error!WaveAudio {
        var ptr: [*c]u8 = undefined;
        var len: u32 = 0;
        var spec: AudioSpec = undefined;
        try ok_or_fail_err(C.SDL_LoadWAV_IO(self.to_c(), close_stream, @ptrCast(@alignCast(&spec)), &ptr, &len));
        const good_ptr = try ptr_cast_or_null_err([*]u8, ptr);
        return WaveAudio{
            .data = good_ptr[0..len],
            .spec = spec,
        };
    }

    pub const Props = struct {
        pub const WINDOWS_HANDLE = Property.new(.POINTER, C.SDL_PROP_IOSTREAM_WINDOWS_HANDLE_POINTER);
        pub const STD_IO_FILE = Property.new(.POINTER, C.SDL_PROP_IOSTREAM_STDIO_FILE_POINTER);
        pub const FILE_DESCRIPTOR = Property.new(.INTEGER, C.SDL_PROP_IOSTREAM_FILE_DESCRIPTOR_NUMBER);
        pub const ANDROID_AASSET = Property.new(.POINTER, C.SDL_PROP_IOSTREAM_ANDROID_AASSET_POINTER);
        pub const MEMORY = Property.new(.POINTER, C.SDL_PROP_IOSTREAM_MEMORY_POINTER);
        pub const MEMORY_SIZE = Property.new(.INTEGER, C.SDL_PROP_IOSTREAM_MEMORY_SIZE_NUMBER);
        pub const DYNAMIC_MEMORY = Property.new(.POINTER, C.SDL_PROP_IOSTREAM_DYNAMIC_MEMORY_POINTER);
        pub const DYNAMIC_CHUNKSIZE = Property.new(.INTEGER, C.SDL_PROP_IOSTREAM_DYNAMIC_CHUNKSIZE_NUMBER);
    };

    pub fn vprintf(stream: *IoStream, fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) Error!usize {
        const result = C.SDL_IOvprintf(stream.to_c(), fmt.ptr, @ptrCast(ap));
        if (result == 0) return Error.SDL_operation_failure;
        return result - 1;
    }
};

pub const IoMode = enum(u8) {
    Read = 0,
    TruncateWrite = 1,
    AppendWrite = 2,
    ReadWrite = 3,
    TruncateReadWrite = 4,
    AppendReadWrite = 5,
    BinaryRead = 6,
    BinaryTruncateWrite = 7,
    BinaryAppendWrite = 8,
    BinaryReadWrite = 9,
    BinaryTruncateReadWrite = 10,
    BinaryAppendReadWrite = 11,

    inline fn to_c(self: IoMode) [*:0]const u8 {
        return STR[@backingInt(self)];
    }

    const STR = [12][*:0]const u8{
        "r",
        "w",
        "a",
        "r+",
        "w+",
        "a+",
        "rb",
        "wb",
        "ab",
        "r+b",
        "w+b",
        "a+b",
    };
};

pub const WaveAudio = struct {
    data: []u8 = undefined,
    spec: AudioSpec = undefined,

    pub fn destroy(self: *WaveAudio) void {
        Mem.free(self.data.ptr);
    }
};

/// Helper struct for SDL functioons that require a `?*FRect` where:
/// - `null` == use entire area
/// - `*FRect` == use specific rect
///
/// As well as four values for edge widths
pub const NinePatchF = extern struct {
    rect_ptr: ?*const RectF = null,
    left: f32 = 0,
    right: f32 = 0,
    top: f32 = 0,
    bottom: f32 = 0,

    pub fn rect(rct: *const RectF, left: f32, right: f32, top: f32, bottom: f32) NinePatchF {
        return NinePatchF{
            .rect_ptr = rct,
            .left = left,
            .right = right,
            .top = top,
            .bottom = bottom,
        };
    }
    pub fn entire_area(left: f32, right: f32, top: f32, bottom: f32) NinePatchF {
        return NinePatchF{
            .rect_ptr = null,
            .left = left,
            .right = right,
            .top = top,
            .bottom = bottom,
        };
    }
    pub inline fn rect_to_c(self: NinePatchF) ?*const C.SDL_FRect {
        return @ptrCast(@alignCast(self.rect_ptr));
    }
};

/// Helper struct for SDL functioons that require a `?*IRect` where:
/// - `null` == use entire area
/// - `*IRect` == use specific rect
///
/// As well as four values for edge widths
pub const NinePatch = extern struct {
    rect_ptr: ?*const Rect = null,
    left: c_int = 0,
    right: c_int = 0,
    top: c_int = 0,
    bottom: c_int = 0,

    pub fn rect(r: *const Rect, left: c_int, right: c_int, top: c_int, bottom: c_int) NinePatch {
        return NinePatch{
            .rect_ptr = r,
            .left = left,
            .right = right,
            .top = top,
            .bottom = bottom,
        };
    }
    pub fn entire_area(left: c_int, right: c_int, top: c_int, bottom: c_int) NinePatch {
        return NinePatch{
            .rect_ptr = null,
            .left = left,
            .right = right,
            .top = top,
            .bottom = bottom,
        };
    }
    pub inline fn rect_to_c(self: NinePatch) ?*const C.SDL_Rect {
        return @ptrCast(@alignCast(self.rect_ptr));
    }
};

pub const PropertiesID = extern struct {
    id: u32 = 0,

    pub const NULL = PropertiesID{ .id = 0 };

    pub inline fn is_null(self: PropertiesID) bool {
        return self.id == 0;
    }

    inline fn new(id: u32) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(id) };
    }

    pub fn global_properties() Error!PropertiesID {
        return new(C.SDL_GetGlobalProperties());
    }
    pub fn create_new() Error!PropertiesID {
        return new(C.SDL_CreateProperties());
    }
    pub fn copy_to(self: PropertiesID, dst_props: PropertiesID) Error!void {
        return ok_or_fail_err(C.SDL_CopyProperties(self.id, dst_props.id));
    }
    pub fn lock(self: PropertiesID) Error!void {
        return ok_or_fail_err(C.SDL_LockProperties(self.id));
    }
    pub fn unlock(self: PropertiesID) void {
        C.SDL_UnlockProperties(self.id);
    }
    pub fn set_pointer_property_with_cleanup(self: PropertiesID, name: [*:0]const u8, value: ?*anyopaque, cleanup: *const PropertyCleanupCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_SetPointerPropertyWithCleanup(self.id, name, value, @ptrCast(@alignCast(cleanup)), userdata));
    }
    pub fn set_pointer_property(self: PropertiesID, name: [*:0]const u8, value: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_SetPointerProperty(self.id, name, value));
    }
    pub fn set_string_property(self: PropertiesID, name: [*:0]const u8, value: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetStringProperty(self.id, name, value));
    }
    pub fn set_integer_property(self: PropertiesID, name: [*:0]const u8, value: i64) Error!void {
        return ok_or_fail_err(C.SDL_SetNumberProperty(self.id, name, value));
    }
    pub fn set_float_property(self: PropertiesID, name: [*:0]const u8, value: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetFloatProperty(self.id, name, value));
    }
    pub fn set_bool_property(self: PropertiesID, name: [*:0]const u8, value: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetBooleanProperty(self.id, name, value));
    }
    pub fn set_property(self: PropertiesID, comptime prop: Property, val: Property.T_VAL(prop)) Error!void {
        switch (prop.kind) {
            PropertyType.BOOLEAN => return self.set_bool_property(prop.name, val),
            PropertyType.INTEGER => return self.set_integer_property(prop.name, val),
            PropertyType.FLOAT => return self.set_float_property(prop.name, val),
            PropertyType.STRING => return self.set_string_property(prop.name, val),
            PropertyType.POINTER => return self.set_pointer_property(prop.name, val),
            else => unreachable,
        }
    }
    pub fn has_property_name(self: PropertiesID, name: [*:0]const u8) bool {
        return C.SDL_HasProperty(self.id, name);
    }
    pub fn get_property_type(self: PropertiesID, name: [*:0]const u8) PropertyType {
        return PropertyType.from_c(C.SDL_GetPropertyType(self.id, name));
    }
    pub fn get_pointer_property_or_default(self: PropertiesID, name: [*:0]const u8, default: ?*anyopaque) ?*anyopaque {
        return C.SDL_GetPointerProperty(self.id, name, default);
    }
    pub fn get_string_property_or_default(self: PropertiesID, name: [*:0]const u8, default: [*:0]const u8) [*:0]const u8 {
        return C.SDL_GetStringProperty(self.id, name, default);
    }
    pub fn get_integer_property_or_default(self: PropertiesID, name: [*:0]const u8, default: i64) i64 {
        return C.SDL_GetNumberProperty(self.id, name, default);
    }
    pub fn get_float_property_or_default(self: PropertiesID, name: [*:0]const u8, default: f32) f32 {
        return C.SDL_GetFloatProperty(self.id, name, default);
    }
    pub fn get_bool_property_or_default(self: PropertiesID, name: [*:0]const u8, default: bool) bool {
        return C.SDL_GetBooleanProperty(self.id, name, default);
    }
    pub fn clear_property(self: PropertiesID, name: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_ClearProperty(self.id, name));
    }
    pub fn do_callback_on_each_property(self: PropertiesID, callback: *EnumeratePropertiesCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_EnumerateProperties(self.id, @ptrCast(@alignCast(callback)), userdata));
    }
    pub fn destroy(self: PropertiesID) void {
        C.SDL_DestroyProperties(self.id);
    }
};

pub const ActionFuncCallback = fn () callconv(.c) void;

pub const Thread = opaque {
    pub const to_c = c_opaque_conversions(Thread, C.SDL_Thread).to_c_ptr;
    pub const from_c = c_opaque_conversions(Thread, C.SDL_Thread).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Thread, C.SDL_Thread).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Thread, C.SDL_Thread).from_c_ptr;

    pub fn create_thread_with_begin_end(thread_func: ?*const ThreadFunc, name: [*:0]const u8, userdata: ?*anyopaque, begin_func: ?*const ActionFuncCallback, end_func: ?*const ActionFuncCallback) Error!*Thread {
        return ptr_cast_or_fail_err(*Thread, C.SDL_CreateThreadRuntime(@ptrCast(thread_func), name, userdata, @ptrCast(begin_func), @ptrCast(end_func)));
    }
    pub fn create_thread_with_props_begin_end(props: PropertiesID, begin_func: ?*const ActionFuncCallback, end_func: ?*const ActionFuncCallback) Error!*Thread {
        return ptr_cast_or_fail_err(*Thread, C.SDL_CreateThreadWithPropertiesRuntime(props.id, @ptrCast(begin_func), @ptrCast(end_func)));
    }
    pub fn create_thread(thread_func: ?*const ThreadFunc, name: [*:0]const u8, userdata: ?*anyopaque) Error!*Thread {
        return create_thread_with_begin_end(thread_func, name, userdata, null, null);
    }
    pub fn create_thread_with_props(props: PropertiesID) Error!*Thread {
        return create_thread_with_props_begin_end(props, null, null);
    }
    pub fn get_name(self: *Thread) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetThreadName(self.to_c_ptr()));
    }
    pub fn get_thread_id(self: *Thread) Error!ThreadID {
        return ThreadID{ .id = try nonzero_or_null_err(C.SDL_GetThreadID(self.to_c_ptr())) };
    }
    pub fn get_current_thread_id() Error!ThreadID {
        return ThreadID{ .id = try nonzero_or_null_err(C.SDL_GetCurrentThreadID()) };
    }
    pub fn set_current_thread_priority(priority: ThreadPriority) Error!void {
        return ok_or_fail_err(C.SDL_SetCurrentThreadPriority(priority.to_c()));
    }
    pub fn wait_for_completion(self: *Thread) Error!c_int {
        var result: c_int = 0;
        C.SDL_WaitThread(self.to_c_ptr(), &result);
        return positive_or_invalid_err(result);
    }
    pub fn get_thread_state(self: *Thread) ThreadState {
        return ThreadState.from_c(C.SDL_GetThreadState(self.to_c_ptr()));
    }
    pub fn detatch(self: *Thread) void {
        C.SDL_DetachThread(self.to_c_ptr());
    }
    pub const CreateProps = struct {
        pub const ENTRY_FUNC = Property.new(.POINTER, C.SDL_PROP_THREAD_CREATE_ENTRY_FUNCTION_POINTER);
        pub const NAME = Property.new(.STRING, C.SDL_PROP_THREAD_CREATE_NAME_STRING);
        pub const USERDATA = Property.new(.POINTER, C.SDL_PROP_THREAD_CREATE_USERDATA_POINTER);
        pub const STACK_SIZE = Property.new(.INTEGER, C.SDL_PROP_THREAD_CREATE_STACKSIZE_NUMBER);
    };
};

pub const ThreadID = extern struct {
    id: C.SDL_ThreadID = 0,
    pub fn set_linux_thread_priority(self: ThreadID, priority: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetLinuxThreadPriority(@intCast(self.id), priority));
    }
    pub fn set_linux_thread_priority_and_policy(self: ThreadID, priority: c_int, schedule_policy: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetLinuxThreadPriorityAndPolicy(@intCast(self.id), priority, schedule_policy));
    }
};

pub const Mutex = opaque {
    pub const to_c = c_opaque_conversions(Mutex, C.SDL_Mutex).to_c_ptr;
    pub const from_c = c_opaque_conversions(Mutex, C.SDL_Mutex).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Mutex, C.SDL_Mutex).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Mutex, C.SDL_Mutex).from_c_ptr;
    pub fn create() Error!*Mutex {
        return ptr_cast_or_fail_err(*Mutex, C.SDL_CreateMutex());
    }
    pub fn wait_lock(self: *Mutex) void {
        C.SDL_LockMutex(self.to_c_ptr());
    }
    pub fn try_lock(self: *Mutex) bool {
        return C.SDL_TryLockMutex(self.to_c_ptr());
    }
    pub fn unlock(self: *Mutex) void {
        C.SDL_UnlockMutex(self.to_c_ptr());
    }
    pub fn destroy(self: *Mutex) void {
        C.SDL_DestroyMutex(self.to_c_ptr());
    }
};

pub const InitState = extern struct {
    status: AtomicInt = .{},
    thread: ThreadID = .{},
    _reserved: ?*anyopaque = null,

    pub const to_c_ptr = c_non_opaque_conversions(InitState, C.SDL_InitState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(InitState, C.SDL_InitState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(InitState, C.SDL_InitState).to_c;
    pub const from_c = c_non_opaque_conversions(InitState, C.SDL_InitState).from_c;
    pub fn should_init(self: *InitState) bool {
        return C.SDL_ShouldInit(self.to_c_ptr());
    }
    pub fn should_quit(self: *InitState) bool {
        return C.SDL_ShouldQuit(self.to_c_ptr());
    }
    pub fn set_initialized_state(self: *InitState, state: bool) void {
        return C.SDL_SetInitialized(self.to_c_ptr(), state);
    }
};

pub const PropertyCleanupCallback = fn (userdata: ?*anyopaque, value_ptr: ?*anyopaque) callconv(.c) void;
pub const EnumeratePropertiesCallback = fn (userdata: ?*anyopaque, props_id: PropertiesID, prop_name: [*:0]const u8) callconv(.c) void;

pub const PropertyType = enum(c_uint) {
    INVALID = C.SDL_PROPERTY_TYPE_INVALID,
    POINTER = C.SDL_PROPERTY_TYPE_POINTER,
    STRING = C.SDL_PROPERTY_TYPE_STRING,
    INTEGER = C.SDL_PROPERTY_TYPE_NUMBER,
    FLOAT = C.SDL_PROPERTY_TYPE_FLOAT,
    BOOLEAN = C.SDL_PROPERTY_TYPE_BOOLEAN,

    pub const to_c = c_enum_conversions(PropertyType, c_uint).to_c;
    pub const from_c = c_enum_conversions(PropertyType, c_uint).from_c;
};

pub const Property = struct {
    kind: PropertyType,
    name: [*:0]const u8,

    pub fn new(kind: PropertyType, name: [*:0]const u8) Property {
        return Property{
            .kind = kind,
            .name = name,
        };
    }

    pub fn T_VAL(comptime self: Property) type {
        return switch (self.kind) {
            .BOOLEAN => bool,
            .FLOAT => f32,
            .INTEGER => i64,
            .STRING => [*:0]const u8,
            .POINTER => ?*anyopaque,
            .INVALID => void,
        };
    }
};

pub const InitStatus = enum(C.SDL_InitStatus) {
    UNINIT = C.SDL_INIT_STATUS_UNINITIALIZED,
    INIT_IN_PROGRESS = C.SDL_INIT_STATUS_INITIALIZING,
    INIT = C.SDL_INIT_STATUS_INITIALIZED,
    UNINIT_IN_PROGRESS = C.SDL_INIT_STATUS_UNINITIALIZING,

    pub const to_c = c_enum_conversions(InitStatus, C.SDL_InitStatus).to_c;
    pub const from_c = c_enum_conversions(InitStatus, C.SDL_InitStatus).from_c;
};

pub const InitFlags = Flags(enum(u32) {
    AUDIO = C.SDL_INIT_AUDIO,
    VIDEO = C.SDL_INIT_VIDEO,
    JOYSTICK = C.SDL_INIT_JOYSTICK,
    HAPTIC = C.SDL_INIT_HAPTIC,
    GAMEPAD = C.SDL_INIT_GAMEPAD,
    EVENTS = C.SDL_INIT_EVENTS,
    SENSOR = C.SDL_INIT_SENSOR,
    CAMERA = C.SDL_INIT_CAMERA,
}, enum(u32) { NONE = 0 });

pub const UserFolder = enum(C.SDL_Folder) {
    HOME = C.SDL_FOLDER_HOME,
    DESKTOP = C.SDL_FOLDER_DESKTOP,
    DOCUMENTS = C.SDL_FOLDER_DOCUMENTS,
    DOWNLOADS = C.SDL_FOLDER_DOWNLOADS,
    MUSIC = C.SDL_FOLDER_MUSIC,
    PICTURES = C.SDL_FOLDER_PICTURES,
    PUBLIC_SHARE = C.SDL_FOLDER_PUBLICSHARE,
    SAVED_GAMES = C.SDL_FOLDER_SAVEDGAMES,
    SCREENSHOTS = C.SDL_FOLDER_SCREENSHOTS,
    TEMPLATES = C.SDL_FOLDER_TEMPLATES,
    VIDEOS = C.SDL_FOLDER_VIDEOS,

    pub const COUNT = C.SDL_FOLDER_COUNT;

    pub const to_c = c_enum_conversions(UserFolder, C.SDL_Folder).to_c;
    pub const from_c = c_enum_conversions(UserFolder, C.SDL_Folder).from_c;
};

pub const FileDialogFilter = extern struct {
    name: ?[*:0]const u8 = null,
    pattern: ?[*:0]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(FileDialogFilter, C.SDL_DialogFileFilter).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FileDialogFilter, C.SDL_DialogFileFilter).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(FileDialogFilter, C.SDL_DialogFileFilter).to_c;
    pub const from_c = c_non_opaque_conversions(FileDialogFilter, C.SDL_DialogFileFilter).from_c;
};

pub const FileDialogCallback = fn (userdata: ?*anyopaque, selected_files: ?[*:null]?[*:0]const u8, selected_filter_index: c_int) callconv(.c) void;

pub const GlobFlags = Flags(enum(u32) {
    CASE_INSENSITIVE = C.SDL_GLOB_CASEINSENSITIVE,
}, enum(u32) { NONE = 0 });

pub const Filesystem = struct {
    pub const EnumerateDirectoryCallback = fn (
        userdata: ?*anyopaque,
        directory_name: [*:0]const u8,
        entry_name: [*:0]const u8,
    ) callconv(.c) EnumerationResult;

    pub fn get_current_directory() Error!OwnedString {
        return OwnedString{ .str = try ptr_cast_or_null_err([*:0]u8, C.SDL_GetCurrentDirectory()) };
    }
    pub fn create_directory(path: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_CreateDirectory(path.ptr));
    }
    pub fn enumerate_directory(
        path: [:0]const u8,
        callback: *const EnumerateDirectoryCallback,
        userdata: ?*anyopaque,
    ) Error!void {
        return ok_or_fail_err(C.SDL_EnumerateDirectory(path.ptr, @ptrCast(callback), userdata));
    }
    pub fn remove_path(path: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_RemovePath(path.ptr));
    }
    pub fn rename_path(old_path: [:0]const u8, new_path: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_RenamePath(old_path.ptr, new_path.ptr));
    }
    pub fn copy_file(old_path: [:0]const u8, new_path: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_CopyFile(old_path.ptr, new_path.ptr));
    }
    pub fn get_path_info(path: [:0]const u8) Error!PathInfo {
        var info = PathInfo{};
        try ok_or_fail_err(C.SDL_GetPathInfo(path.ptr, info.to_c_ptr()));
        return info;
    }
    pub fn glob_directory(
        path: [:0]const u8,
        pattern: ?[:0]const u8,
        flags: GlobFlags,
    ) Error!DirectoryGlob {
        var count: c_int = 0;
        const pattern_ptr: ?[*:0]const u8 = if (pattern) |p| p.ptr else null;
        const result = C.SDL_GlobDirectory(path.ptr, pattern_ptr, flags.raw, &count);
        if (result == null) return Error.SDL_null_value;
        const list: [*][*:0]const u8 = @ptrCast(result);
        return .{ .strings = list[0..@intCast(count)] };
    }

    pub fn get_app_executable_directory() Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetBasePath());
    }
    pub fn get_user_data_directory(org_name: [*:0]const u8, app_name: [*:0]const u8) Error!OwnedString {
        return OwnedString{ .str = try ptr_cast_or_null_err([*:0]u8, C.SDL_GetPrefPath(org_name, app_name)) };
    }
    // VERIFY(rule 2.1): SDL_GetUserFolder returns a const string owned by SDL,
    // not a heap allocation, so wrapping it in OwnedString invited an
    // invalid free. Return the borrowed string instead.
    pub fn get_user_folder(folder_kind: UserFolder) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetUserFolder(folder_kind.to_c()));
    }
    //CHECKPOINT

    pub const FileDialogProps = struct {
        pub const FILTERS = Property.new(.POINTER, C.SDL_PROP_FILE_DIALOG_FILTERS_POINTER);
        pub const NUM_FILTERS = Property.new(.INTEGER, C.SDL_PROP_FILE_DIALOG_NFILTERS_NUMBER);
        pub const WINDOW = Property.new(.POINTER, C.SDL_PROP_FILE_DIALOG_WINDOW_POINTER);
        pub const LOCATION = Property.new(.STRING, C.SDL_PROP_FILE_DIALOG_LOCATION_STRING);
        pub const ALLOW_MANY = Property.new(.BOOLEAN, C.SDL_PROP_FILE_DIALOG_MANY_BOOLEAN);
        pub const TITLE = Property.new(.STRING, C.SDL_PROP_FILE_DIALOG_TITLE_STRING);
        pub const ACCEPT_STR = Property.new(.STRING, C.SDL_PROP_FILE_DIALOG_ACCEPT_STRING);
        pub const CANCEL_STR = Property.new(.STRING, C.SDL_PROP_FILE_DIALOG_CANCEL_STRING);
    };
};

pub const FileDialogType = enum(C.SDL_FileDialogType) {
    OPEN_FILE = C.SDL_FILEDIALOG_OPENFILE,
    SAVE_FILE = C.SDL_FILEDIALOG_SAVEFILE,
    OPEN_FOLDER = C.SDL_FILEDIALOG_OPENFOLDER,

    pub const to_c = c_enum_conversions(FileDialogType, C.SDL_FileDialogType).to_c;
    pub const from_c = c_enum_conversions(FileDialogType, C.SDL_FileDialogType).from_c;
};

pub const AsyncIo = opaque {
    pub const to_c_ptr = c_opaque_conversions(AsyncIo, C.SDL_AsyncIO).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(AsyncIo, C.SDL_AsyncIO).from_c_ptr;

    pub inline fn from_file(file_path: [*:0]const u8, mode: IoMode) Error!*AsyncIo {
        return ptr_cast_or_null_err(*AsyncIo, C.SDL_AsyncIOFromFile(file_path, mode.to_c()));
    }
    // VERIFY(rule 2.1): SDL_GetAsyncIOSize returns 0 for both an empty file and
    // failure, so an error-union wrapper cannot distinguish those cases. Mirror
    // the C return value and let callers use SDL_GetError() when needed.
    pub inline fn get_size(self: *AsyncIo) u64 {
        return C.SDL_GetAsyncIOSize(self.to_c_ptr());
    }
    pub inline fn read_to(self: *AsyncIo, dst: *anyopaque, self_byte_offset: u64, read_len: u64, async_io_queue: *AsyncIoQueue, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_ReadAsyncIO(self.to_c_ptr(), dst, self_byte_offset, read_len, async_io_queue, userdata));
    }
    pub inline fn write_from(self: *AsyncIo, src: *anyopaque, self_byte_offset: u64, write_len: u64, async_io_queue: *AsyncIoQueue, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_WriteAsyncIO(self.to_c_ptr(), src, self_byte_offset, write_len, async_io_queue, userdata));
    }
    pub inline fn close(self: *AsyncIo, flush: bool, async_io_queue: *AsyncIoQueue, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_CloseAsyncIO(self.to_c_ptr(), flush, async_io_queue, userdata));
    }
};

pub const AsyncIoTaskType = enum(C.SDL_AsyncIOTaskType) {
    READ = C.SDL_ASYNCIO_TASK_READ,
    WRITE = C.SDL_ASYNCIO_TASK_WRITE,
    CLOSE = C.SDL_ASYNCIO_TASK_CLOSE,

    pub const to_c = c_enum_conversions(AsyncIoTaskType, C.SDL_AsyncIOTaskType).to_c;
    pub const from_c = c_enum_conversions(AsyncIoTaskType, C.SDL_AsyncIOTaskType).from_c;
};

pub const AsyncIoResult = enum(C.SDL_AsyncIOResult) {
    COMPLETE = C.SDL_ASYNCIO_COMPLETE,
    FAILURE = C.SDL_ASYNCIO_FAILURE,
    CANCELED = C.SDL_ASYNCIO_CANCELED,

    pub const to_c = c_enum_conversions(AsyncIoResult, C.SDL_AsyncIOResult).to_c;
    pub const from_c = c_enum_conversions(AsyncIoResult, C.SDL_AsyncIOResult).from_c;
};

pub const AsyncIoOutcome = extern struct {
    async_io: ?*AsyncIo = null,
    type: AsyncIoTaskType = .CLOSE,
    result: AsyncIoResult = .CANCELED,
    buffer: ?*anyopaque = null,
    offset: u64 = 0,
    bytes_requested: u64 = 0,
    bytes_transferred: u64 = 0,
    userdata: ?*anyopaque = null,

    pub const to_c_ptr = c_non_opaque_conversions(AsyncIoOutcome, C.SDL_AsyncIOOutcome).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AsyncIoOutcome, C.SDL_AsyncIOOutcome).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AsyncIoOutcome, C.SDL_AsyncIOOutcome).to_c;
    pub const from_c = c_non_opaque_conversions(AsyncIoOutcome, C.SDL_AsyncIOOutcome).from_c;
};

pub const AsyncIoQueue = opaque {
    pub const to_c_ptr = c_opaque_conversions(AsyncIoQueue, C.SDL_AsyncIOQueue).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(AsyncIoQueue, C.SDL_AsyncIOQueue).from_c_ptr;
    pub inline fn create() Error!*AsyncIoQueue {
        return ptr_cast_or_fail_err(*AsyncIoQueue, C.SDL_CreateAsyncIOQueue());
    }
    pub inline fn destroy(self: *AsyncIoQueue) void {
        C.SDL_DestroyAsyncIOQueue(self.to_c_ptr());
    }
    pub inline fn get_next_completed(self: *AsyncIoQueue) ?AsyncIoOutcome {
        var outcome: AsyncIoOutcome = undefined;
        if (!C.SDL_GetAsyncIOResult(self.to_c_ptr(), @ptrCast(@alignCast(&outcome)))) return null;
        return outcome;
    }
    pub inline fn wait_ms_for_next_complete(self: *AsyncIoQueue, timeout_ms: u32) ?AsyncIoOutcome {
        var outcome: AsyncIoOutcome = undefined;
        if (!C.SDL_WaitAsyncIOResult(self.to_c_ptr(), @ptrCast(@alignCast(&outcome)), @intCast(timeout_ms))) return null;
        return outcome;
    }
    pub inline fn wait_until_next_complete(self: *AsyncIoQueue) ?AsyncIoOutcome {
        var outcome: AsyncIoOutcome = undefined;
        if (!C.SDL_WaitAsyncIOResult(self.to_c_ptr(), @ptrCast(@alignCast(&outcome)), -1)) return null;
        return outcome;
    }
    pub inline fn cancel_all_waiting(self: *AsyncIoQueue) void {
        C.SDL_SignalAsyncIOQueue(self.to_c_ptr());
    }
    pub inline fn load_file(self: *AsyncIoQueue, file_name: [*:0]const u8, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_LoadFileAsync(file_name, self.to_c_ptr(), userdata));
    }
};
// pub const SDL_SpinLock = c_int;
// pub const struct_SDL_AtomicInt = extern struct {
//     value: c_int = @import("std").mem.zeroes(c_int),
// };

// pub const SDL_AtomicU32 = struct_SDL_AtomicU32;

pub const AtomicInt = extern struct {
    val: c_int = 0,

    pub const to_c_ptr = c_non_opaque_conversions(AtomicInt, C.SDL_AtomicInt).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AtomicInt, C.SDL_AtomicInt).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AtomicInt, C.SDL_AtomicInt).to_c;
    pub const from_c = c_non_opaque_conversions(AtomicInt, C.SDL_AtomicInt).from_c;

    pub fn compare_and_swap(self: *AtomicInt, old_val_matches: c_int, new_val: c_int) bool {
        return C.SDL_CompareAndSwapAtomicInt(self.to_c_ptr(), old_val_matches, new_val);
    }
    pub fn set(self: *AtomicInt, val: c_int) c_int {
        return C.SDL_SetAtomicInt(self.to_c_ptr(), val);
    }
    pub fn add(self: *AtomicInt, val: c_int) c_int {
        return C.SDL_AddAtomicInt(self.to_c_ptr(), val);
    }
    pub fn get(self: *AtomicInt) c_int {
        return C.SDL_GetAtomicInt(self.to_c_ptr());
    }
    pub fn increment(self: *AtomicInt) c_int {
        return C.SDL_AddAtomicInt(self.to_c_ptr(), 1);
    }
    pub fn decrement(self: *AtomicInt) c_int {
        return C.SDL_AddAtomicInt(self.to_c_ptr(), -1);
    }
};

pub const TlsId = extern struct {
    id: AtomicInt,

    pub const to_c_ptr = c_non_opaque_conversions(TlsId, C.SDL_TLSID).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TlsId, C.SDL_TLSID).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(TlsId, C.SDL_TLSID).to_c;
    pub const from_c = c_non_opaque_conversions(TlsId, C.SDL_TLSID).from_c;
    pub fn get(self: *TlsId) ?*anyopaque {
        return C.SDL_GetTLS(self.to_c_ptr());
    }
    pub fn set(self: *TlsId, value: ?*const anyopaque, destructor: ?*const TlsDestructorCallback) Error!void {
        return ok_or_fail_err(C.SDL_SetTLS(self.to_c_ptr(), value, @ptrCast(destructor)));
    }
    pub fn cleanup() void {
        C.SDL_CleanupTLS();
    }
};

pub const TlsDestructorCallback = fn (value: ?*anyopaque) callconv(.c) void;

pub const Tls = opaque {};

pub const ThreadPriority = enum(C.SDL_ThreadPriority) {
    LOW = C.SDL_THREAD_PRIORITY_LOW,
    NORMAL = C.SDL_THREAD_PRIORITY_NORMAL,
    HIGH = C.SDL_THREAD_PRIORITY_HIGH,
    TIME_CRITICAL = C.SDL_THREAD_PRIORITY_TIME_CRITICAL,

    pub const to_c = c_enum_conversions(ThreadPriority, C.SDL_ThreadPriority).to_c;
    pub const from_c = c_enum_conversions(ThreadPriority, C.SDL_ThreadPriority).from_c;
};

pub const ThreadState = enum(C.SDL_ThreadState) {
    UNKNOWN = C.SDL_THREAD_UNKNOWN,
    ALIVE = C.SDL_THREAD_ALIVE,
    DETACHED = C.SDL_THREAD_DETACHED,
    COMPLETE = C.SDL_THREAD_COMPLETE,

    pub const to_c = c_enum_conversions(ThreadState, C.SDL_ThreadState).to_c;
    pub const from_c = c_enum_conversions(ThreadState, C.SDL_ThreadState).from_c;
};

pub const ThreadFunc = fn (userdata: ?*anyopaque) callconv(.c) c_int;

pub const RwLock = opaque {
    pub const to_c_ptr = c_opaque_conversions(RwLock, C.SDL_RWLock).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(RwLock, C.SDL_RWLock).from_c_ptr;
    pub fn create() Error!*RwLock {
        return ptr_cast_or_fail_err(*RwLock, C.SDL_CreateRWLock());
    }
    pub fn lock_shared(self: *RwLock) void {
        C.SDL_LockRWLockForReading(self.to_c_ptr());
    }
    pub fn lock_exclusive(self: *RwLock) void {
        C.SDL_LockRWLockForWriting(self.to_c_ptr());
    }
    pub fn try_lock_shared(self: *RwLock) bool {
        return C.SDL_TryLockRWLockForReading(self.to_c_ptr());
    }
    pub fn try_lock_exclusive(self: *RwLock) bool {
        return C.SDL_TryLockRWLockForWriting(self.to_c_ptr());
    }
    pub fn unlock(self: *RwLock) void {
        C.SDL_UnlockRWLock(self.to_c_ptr());
    }
    pub fn destroy(self: *RwLock) void {
        C.SDL_DestroyRWLock(self.to_c_ptr());
    }
};

pub const Semaphore = opaque {
    pub const to_c_ptr = c_opaque_conversions(Semaphore, C.SDL_Semaphore).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Semaphore, C.SDL_Semaphore).from_c_ptr;
    pub fn create(initial_value: u32) Error!*Semaphore {
        return ptr_cast_or_fail_err(*Semaphore, C.SDL_CreateSemaphore(initial_value));
    }
    pub fn destroy(self: *Semaphore) void {
        C.SDL_DestroySemaphore(self.to_c_ptr());
    }
    pub fn wait(self: *Semaphore) void {
        C.SDL_WaitSemaphore(self.to_c_ptr());
    }
    pub fn try_wait(self: *Semaphore) bool {
        return C.SDL_TryWaitSemaphore(self.to_c_ptr());
    }
    pub fn wait_timeout(self: *Semaphore, timeout_ms: i32) bool {
        return C.SDL_WaitSemaphoreTimeout(self.to_c_ptr(), timeout_ms);
    }
    pub fn signal(self: *Semaphore) void {
        C.SDL_SignalSemaphore(self.to_c_ptr());
    }
    pub fn get_value(self: *Semaphore) u32 {
        return C.SDL_GetSemaphoreValue(self.to_c_ptr());
    }
};

pub const Condition = opaque {
    pub const to_c_ptr = c_opaque_conversions(Condition, C.SDL_Condition).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Condition, C.SDL_Condition).from_c_ptr;
    pub fn create() Error!*Condition {
        return ptr_cast_or_fail_err(*Condition, C.SDL_CreateCondition());
    }
    pub fn destroy(self: *Condition) void {
        C.SDL_DestroyCondition(self.to_c_ptr());
    }
    pub fn signal(self: *Condition) void {
        C.SDL_SignalCondition(self.to_c_ptr());
    }
    pub fn broadcast(self: *Condition) void {
        C.SDL_BroadcastCondition(self.to_c_ptr());
    }
    pub fn wait(self: *Condition, mutex: *Mutex) void {
        C.SDL_WaitCondition(self.to_c_ptr(), mutex.to_c_ptr());
    }
    pub fn wait_timeout(self: *Condition, mutex: *Mutex, timeout_ms: i32) bool {
        return C.SDL_WaitConditionTimeout(self.to_c_ptr(), mutex.to_c_ptr(), timeout_ms);
    }
};

pub const AudioFormat = enum(C.SDL_AudioFormat) {
    UNKNOWN = C.SDL_AUDIO_UNKNOWN,
    U8 = C.SDL_AUDIO_U8,
    I8 = C.SDL_AUDIO_S8,
    I16_LE = C.SDL_AUDIO_S16LE,
    I16_BE = C.SDL_AUDIO_S16BE,
    I32_LE = C.SDL_AUDIO_S32LE,
    I32_BE = C.SDL_AUDIO_S32BE,
    // VERIFY: the F32 endianness tags were swapped, mapping F32_LE to the
    // big-endian C constant and vice versa.
    F32_LE = C.SDL_AUDIO_F32LE,
    F32_BE = C.SDL_AUDIO_F32BE,

    pub const to_c = c_enum_conversions(AudioFormat, C.SDL_AudioFormat).to_c;
    pub const from_c = c_enum_conversions(AudioFormat, C.SDL_AudioFormat).from_c;

    pub fn bit_size(self: AudioFormat) c_uint {
        return @intCast(C.SDL_AUDIO_BITSIZE(self.to_c()));
    }

    pub fn byte_size(self: AudioFormat) c_uint {
        return @intCast(C.SDL_AUDIO_BYTESIZE(self.to_c()));
    }

    pub fn is_float(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISFLOAT(self.to_c()) > 0;
    }
    pub fn is_integer(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISFLOAT(self.to_c()) == 0;
    }
    pub fn is_big_endian(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISBIGENDIAN(self.to_c()) > 0;
    }
    pub fn is_little_endian(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISBIGENDIAN(self.to_c()) == 0;
    }
    pub fn is_signed(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISSIGNED(self.to_c()) > 0;
    }
    pub fn is_unsigned(self: AudioFormat) bool {
        return C.SDL_AUDIO_ISSIGNED(self.to_c()) == 0;
    }
};

pub const FlipMode = enum(c_uint) {
    NONE = C.SDL_FLIP_NONE,
    HORIZONTAL = C.SDL_FLIP_HORIZONTAL,
    VERTICAL = C.SDL_FLIP_VERTICAL,
    // HORIZ_VERT = C.SDL_FLIP_HORIZONTAL | C.SDL_FLIP_VERTICAL,

    pub const to_c = c_enum_conversions(FlipMode, C.SDL_FlipMode).to_c;
    pub const from_c = c_enum_conversions(FlipMode, C.SDL_FlipMode).from_c;
};

pub const Sensor = opaque {
    pub const to_c_ptr = c_opaque_conversions(Sensor, C.SDL_Sensor).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Sensor, C.SDL_Sensor).from_c_ptr;
    pub fn get_properties(self: *Sensor) PropertiesID {
        return .{ .id = C.SDL_GetSensorProperties(self.to_c_ptr()) };
    }
    pub fn get_name(self: *Sensor) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetSensorName(self.to_c_ptr()));
    }
    pub fn get_type(self: *Sensor) SensorType {
        return SensorType.from_c(C.SDL_GetSensorType(self.to_c_ptr()));
    }
    pub fn get_non_portable_type(self: *Sensor) c_int {
        return C.SDL_GetSensorNonPortableType(self.to_c_ptr());
    }
    pub fn get_id(self: *Sensor) SensorID {
        return .{ .id = C.SDL_GetSensorID(self.to_c_ptr()) };
    }
    pub fn get_data(self: *Sensor, data: []f32) Error!void {
        return ok_or_fail_err(C.SDL_GetSensorData(self.to_c_ptr(), data.ptr, @intCast(data.len)));
    }
    pub fn close(self: *Sensor) void {
        C.SDL_CloseSensor(self.to_c_ptr());
    }
    pub fn update_all() void {
        C.SDL_UpdateSensors();
    }

    pub const AccelerometerNeutralGravity = C.SDL_STANDARD_GRAVITY;
};

pub const HapticID = extern struct {
    id: u32,

    pub fn get_all() Error!OwnedArray(HapticID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetHaptics(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_name(id: HapticID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetHapticNameForID(id.id));
    }
    pub fn open(id: HapticID) Error!*Haptic {
        return ptr_cast_or_fail_err(*Haptic, C.SDL_OpenHaptic(id.id));
    }
    pub fn get_existing(id: HapticID) ?*Haptic {
        return @ptrCast(C.SDL_GetHapticFromID(id.id));
    }
};

pub const Haptic = opaque {
    pub const to_c_ptr = c_opaque_conversions(Haptic, C.SDL_Haptic).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Haptic, C.SDL_Haptic).from_c_ptr;

    pub fn get_id(haptic: *Haptic) HapticID {
        return .{ .id = C.SDL_GetHapticID(haptic.to_c_ptr()) };
    }
    pub fn get_name(haptic: *Haptic) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetHapticName(haptic.to_c_ptr()));
    }
    pub fn is_mouse_haptic() bool {
        return C.SDL_IsMouseHaptic();
    }
    pub fn open_from_mouse() Error!*Haptic {
        return ptr_cast_or_fail_err(*Haptic, C.SDL_OpenHapticFromMouse());
    }
    pub fn is_joystick_haptic(joystick: *Joystick) bool {
        return C.SDL_IsJoystickHaptic(joystick.to_c_ptr());
    }
    pub fn open_from_joystick(joystick: *Joystick) Error!*Haptic {
        return ptr_cast_or_fail_err(*Haptic, C.SDL_OpenHapticFromJoystick(joystick.to_c_ptr()));
    }
    pub fn close(haptic: *Haptic) void {
        C.SDL_CloseHaptic(haptic.to_c_ptr());
    }
    pub fn get_max_effects(haptic: *Haptic) c_int {
        return C.SDL_GetMaxHapticEffects(haptic.to_c_ptr());
    }
    pub fn get_max_effects_playing(haptic: *Haptic) c_int {
        return C.SDL_GetMaxHapticEffectsPlaying(haptic.to_c_ptr());
    }
    pub fn get_features(haptic: *Haptic) u32 {
        return C.SDL_GetHapticFeatures(haptic.to_c_ptr());
    }
    pub fn get_num_axes(haptic: *Haptic) c_int {
        return C.SDL_GetNumHapticAxes(haptic.to_c_ptr());
    }
    pub fn is_effect_supported(haptic: *Haptic, effect: *const HapticEffect) bool {
        return C.SDL_HapticEffectSupported(haptic.to_c_ptr(), @ptrCast(effect));
    }
    pub fn create_effect(haptic: *Haptic, effect: *const HapticEffect) Error!HapticEffectID {
        const id = C.SDL_CreateHapticEffect(haptic.to_c_ptr(), @ptrCast(effect));
        if (id < 0) return Error.SDL_operation_failure;
        return id;
    }
    pub fn update_effect(haptic: *Haptic, effect_id: HapticEffectID, effect: *const HapticEffect) Error!void {
        return ok_or_fail_err(C.SDL_UpdateHapticEffect(haptic.to_c_ptr(), effect_id, @ptrCast(effect)));
    }
    pub fn run_effect(haptic: *Haptic, effect_id: HapticEffectID, iterations: u32) Error!void {
        return ok_or_fail_err(C.SDL_RunHapticEffect(haptic.to_c_ptr(), effect_id, iterations));
    }
    pub fn stop_effect(haptic: *Haptic, effect_id: HapticEffectID) Error!void {
        return ok_or_fail_err(C.SDL_StopHapticEffect(haptic.to_c_ptr(), effect_id));
    }
    pub fn destroy_effect(haptic: *Haptic, effect_id: HapticEffectID) void {
        C.SDL_DestroyHapticEffect(haptic.to_c_ptr(), effect_id);
    }
    pub fn get_effect_status(haptic: *Haptic, effect_id: HapticEffectID) bool {
        return C.SDL_GetHapticEffectStatus(haptic.to_c_ptr(), effect_id);
    }
    pub fn set_gain(haptic: *Haptic, gain: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetHapticGain(haptic.to_c_ptr(), gain));
    }
    pub fn set_autocenter(haptic: *Haptic, autocenter: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetHapticAutocenter(haptic.to_c_ptr(), autocenter));
    }
    pub fn pause(haptic: *Haptic) Error!void {
        return ok_or_fail_err(C.SDL_PauseHaptic(haptic.to_c_ptr()));
    }
    pub fn resume_playback(haptic: *Haptic) Error!void {
        return ok_or_fail_err(C.SDL_ResumeHaptic(haptic.to_c_ptr()));
    }
    pub fn stop_effects(haptic: *Haptic) Error!void {
        return ok_or_fail_err(C.SDL_StopHapticEffects(haptic.to_c_ptr()));
    }
    pub fn is_rumble_supported(haptic: *Haptic) bool {
        return C.SDL_HapticRumbleSupported(haptic.to_c_ptr());
    }
    pub fn init_rumble(haptic: *Haptic) Error!void {
        return ok_or_fail_err(C.SDL_InitHapticRumble(haptic.to_c_ptr()));
    }
    pub fn play_rumble(haptic: *Haptic, strength: f32, length_ms: u32) Error!void {
        return ok_or_fail_err(C.SDL_PlayHapticRumble(haptic.to_c_ptr(), strength, length_ms));
    }
    pub fn stop_rumble(haptic: *Haptic) Error!void {
        return ok_or_fail_err(C.SDL_StopHapticRumble(haptic.to_c_ptr()));
    }
};

pub const HapticDirection = extern struct {
    type: HapticDirectionType = .POLAR,
    dir: [3]i32 = @splat(0),

    pub const to_c_ptr = c_non_opaque_conversions(HapticDirection, C.SDL_HapticDirection).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticDirection, C.SDL_HapticDirection).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticDirection, C.SDL_HapticDirection).to_c;
    pub const from_c = c_non_opaque_conversions(HapticDirection, C.SDL_HapticDirection).from_c;
};

pub const HapticConstant = extern struct {
    type: HapticType = .blank(),
    direction: HapticDirection = .{},
    duration_ms: u32 = 0,
    delay_ms: u16 = 0,
    trigger_button: u16 = 0,
    trigger_button_cooldown_ms: u16 = 0,
    level: i16 = 0,
    start_to_max_ratio_ms: u16 = 0,
    start_ratio: u16 = 32767,
    max_to_end_ratio_ms: u16 = 0,
    end_ratio: u16 = 32767,

    pub const to_c_ptr = c_non_opaque_conversions(HapticConstant, C.SDL_HapticConstant).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticConstant, C.SDL_HapticConstant).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticConstant, C.SDL_HapticConstant).to_c;
    pub const from_c = c_non_opaque_conversions(HapticConstant, C.SDL_HapticConstant).from_c;
};

pub const HapticPeriodic = extern struct {
    type: HapticType = .blank(),
    direction: HapticDirection = .{},
    duration_ms: u32 = 0,
    delay_ms: u16 = 0,
    trigger_button: u16 = 0,
    trigger_button_cooldown_ms: u16 = 0,
    period_ms: u16 = 0,
    magnitude: i16 = 0,
    magnitude_offset: i16 = 0,
    phase_shift: u16 = 0,
    start_to_max_ratio_ms: u16 = 0,
    start_ratio: u16 = 32767,
    max_to_end_ratio_ms: u16 = 0,
    end_ratio: u16 = 32767,

    pub const to_c_ptr = c_non_opaque_conversions(HapticPeriodic, C.SDL_HapticPeriodic).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticPeriodic, C.SDL_HapticPeriodic).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticPeriodic, C.SDL_HapticPeriodic).to_c;
    pub const from_c = c_non_opaque_conversions(HapticPeriodic, C.SDL_HapticPeriodic).from_c;
};

pub const HapticCondition = extern struct {
    type: HapticType = .blank(),
    direction: HapticDirection = .{},
    duration_ms: u32 = 0,
    delay_ms: u16 = 0,
    trigger_button: u16 = 0,
    trigger_button_cooldown_ms: u16 = 0,
    right_sat: [3]u16 = @splat(0),
    left_sat: [3]u16 = @splat(0),
    right_coeff: [3]i16 = @splat(0),
    left_coeff: [3]i16 = @splat(0),
    deadband: [3]u16 = @splat(0),
    center: [3]i16 = @splat(0),

    pub const to_c_ptr = c_non_opaque_conversions(HapticCondition, C.SDL_HapticCondition).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticCondition, C.SDL_HapticCondition).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticCondition, C.SDL_HapticCondition).to_c;
    pub const from_c = c_non_opaque_conversions(HapticCondition, C.SDL_HapticCondition).from_c;
};

pub const HapticRamp = extern struct {
    type: HapticType = .blank(),
    direction: HapticDirection = .{},
    duration_ms: u32 = 0,
    delay_ms: u16 = 0,
    trigger_button: u16 = 0,
    trigger_button_cooldown_ms: u16 = 0,
    start_level: i16 = 0,
    end_level: i16 = 0,
    start_to_max_ratio_ms: u16 = 0,
    start_ratio: u16 = 32767,
    max_to_end_ratio_ms: u16 = 0,
    end_ratio: u16 = 32767,

    pub const to_c_ptr = c_non_opaque_conversions(HapticRamp, C.SDL_HapticRamp).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticRamp, C.SDL_HapticRamp).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticRamp, C.SDL_HapticRamp).to_c;
    pub const from_c = c_non_opaque_conversions(HapticRamp, C.SDL_HapticRamp).from_c;
};

pub const HapticDualMotor = extern struct {
    type: HapticType = .blank(),
    duration_ms: u32 = 0,
    large_magnitude: u16 = 0,
    small_magnitude: u16 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(HapticDualMotor, C.SDL_HapticLeftRight).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticDualMotor, C.SDL_HapticLeftRight).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticDualMotor, C.SDL_HapticLeftRight).to_c;
    pub const from_c = c_non_opaque_conversions(HapticDualMotor, C.SDL_HapticLeftRight).from_c;
};

pub const HapticCustom = extern struct {
    type: HapticType = .blank(),
    direction: HapticDirection = .{},
    duration_ms: u32 = 0,
    delay_ms: u16 = 0,
    trigger_button: u16 = 0,
    trigger_button_cooldown_ms: u16 = 0,
    channels: u8 = 0,
    period: u16 = 0,
    samples: u16 = 0,
    data: ?[*]u16 = null,
    start_to_max_ratio_ms: u16 = 0,
    start_ratio: u16 = 32767,
    max_to_end_ratio_ms: u16 = 0,
    end_ratio: u16 = 32767,

    // VERIFY: these conversions used HapticDualMotor as the wrapper type.
    pub const to_c_ptr = c_non_opaque_conversions(HapticCustom, C.SDL_HapticCustom).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticCustom, C.SDL_HapticCustom).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticCustom, C.SDL_HapticCustom).to_c;
    pub const from_c = c_non_opaque_conversions(HapticCustom, C.SDL_HapticCustom).from_c;
};

pub const HapticEffect = extern union {
    type: HapticType,
    constant: HapticConstant,
    periodic: HapticPeriodic,
    condition: HapticCondition,
    ramp: HapticRamp,
    dual_motor: HapticDualMotor,
    custom: HapticCustom,

    pub const to_c_ptr = c_non_opaque_conversions(HapticEffect, C.SDL_HapticEffect).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HapticEffect, C.SDL_HapticEffect).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HapticEffect, C.SDL_HapticEffect).to_c;
    pub const from_c = c_non_opaque_conversions(HapticEffect, C.SDL_HapticEffect).from_c;

    pub const INFINITE_DURATION: u32 = C.SDL_HAPTIC_INFINITY;
};

pub const HapticType = Flags(
    enum(u16) {
        CONSTANT = C.SDL_HAPTIC_CONSTANT,
        SINE = C.SDL_HAPTIC_SINE,
        SQUARE = C.SDL_HAPTIC_SQUARE,
        TRIANGLE = C.SDL_HAPTIC_TRIANGLE,
        SAWTOOTHUP = C.SDL_HAPTIC_SAWTOOTHUP,
        SAWTOOTHDOWN = C.SDL_HAPTIC_SAWTOOTHDOWN,
        RAMP = C.SDL_HAPTIC_RAMP,
        SPRING = C.SDL_HAPTIC_SPRING,
        DAMPER = C.SDL_HAPTIC_DAMPER,
        INERTIA = C.SDL_HAPTIC_INERTIA,
        FRICTION = C.SDL_HAPTIC_FRICTION,
        DUAL_MOTOR = C.SDL_HAPTIC_LEFTRIGHT,
        CUSTOM = C.SDL_HAPTIC_CUSTOM,
    },
    enum(u16) {
        CONSTANT = C.SDL_HAPTIC_CONSTANT,
        PERIODIC = C.SDL_HAPTIC_SINE | C.SDL_HAPTIC_SINE | C.SDL_HAPTIC_SQUARE | C.SDL_HAPTIC_TRIANGLE | C.SDL_HAPTIC_SAWTOOTHUP | C.SDL_HAPTIC_SAWTOOTHDOWN,
        RAMP = C.SDL_HAPTIC_RAMP,
        CONDITION = C.SDL_HAPTIC_SPRING | C.SDL_HAPTIC_DAMPER | C.SDL_HAPTIC_INERTIA | C.SDL_HAPTIC_FRICTION,
        DUAL_MOTOR = C.SDL_HAPTIC_LEFTRIGHT,
        CUSTOM = C.SDL_HAPTIC_CUSTOM,
    },
);

// VERIFY(rule 7): this passed `null` as the group type to Flags, which is not a
// valid type argument. Use the new SimpleFlags variant and a non-exhaustive
// enum so reserved/unknown C bits are representable.
pub const HapticFeatures = Root.Flags.SimpleFlags(c_uint, enum(c_uint) {
    CONSTANT = C.SDL_HAPTIC_CONSTANT,
    SINE = C.SDL_HAPTIC_SINE,
    SQUARE = C.SDL_HAPTIC_SQUARE,
    TRIANGLE = C.SDL_HAPTIC_TRIANGLE,
    SAWTOOTHUP = C.SDL_HAPTIC_SAWTOOTHUP,
    SAWTOOTHDOWN = C.SDL_HAPTIC_SAWTOOTHDOWN,
    RAMP = C.SDL_HAPTIC_RAMP,
    SPRING = C.SDL_HAPTIC_SPRING,
    DAMPER = C.SDL_HAPTIC_DAMPER,
    INERTIA = C.SDL_HAPTIC_INERTIA,
    FRICTION = C.SDL_HAPTIC_FRICTION,
    DUAL_MOTOR = C.SDL_HAPTIC_LEFTRIGHT,
    CUSTOM = C.SDL_HAPTIC_CUSTOM,
    GAIN = C.SDL_HAPTIC_GAIN,
    AUTOCENTER = C.SDL_HAPTIC_AUTOCENTER,
    STATUS = C.SDL_HAPTIC_STATUS,
    PAUSE = C.SDL_HAPTIC_PAUSE,
    _,
});

pub const HapticDirectionType = enum(u8) {
    POLAR = C.SDL_HAPTIC_POLAR,
    CARTESIAN = C.SDL_HAPTIC_CARTESIAN,
    SPHERICAL = C.SDL_HAPTIC_SPHERICAL,
    STEERING_AXIS = C.SDL_HAPTIC_STEERING_AXIS,

    pub const to_c = c_enum_conversions(HapticDirectionType, u8).to_c;
    pub const from_c = c_enum_conversions(HapticDirectionType, u8).from_c;
};

pub const OpenGL = struct {
    pub fn load_library(path: ?[:0]const u8) Error!void {
        const path_ptr: ?[*:0]const u8 = if (path) |p| p.ptr else null;
        return ok_or_fail_err(C.SDL_GL_LoadLibrary(path_ptr));
    }
    pub fn get_proc_address(proc_name: [:0]const u8) Error!FunctionPointer {
        const ptr = C.SDL_GL_GetProcAddress(proc_name.ptr);
        if (ptr == null) return Error.SDL_null_value;
        return ptr;
    }
    pub fn unload_library() void {
        C.SDL_GL_UnloadLibrary();
    }
    pub fn is_extension_supported(extension: [:0]const u8) bool {
        return C.SDL_GL_ExtensionSupported(extension.ptr);
    }
    pub fn reset_attributes() void {
        C.SDL_GL_ResetAttributes();
    }
    pub fn set_attribute(attr: GlAttr, value: c_int) Error!void {
        return ok_or_fail_err(C.SDL_GL_SetAttribute(attr.to_c(), value));
    }
    pub fn get_attribute(attr: GlAttr) Error!c_int {
        var value: c_int = 0;
        try ok_or_fail_err(C.SDL_GL_GetAttribute(attr.to_c(), &value));
        return value;
    }
    pub fn get_current_window() ?*Window {
        return @ptrCast(C.SDL_GL_GetCurrentWindow());
    }
    pub fn get_current_context() ?*GlContext {
        return @ptrCast(C.SDL_GL_GetCurrentContext());
    }
    pub fn set_swap_interval(interval: c_int) Error!void {
        return ok_or_fail_err(C.SDL_GL_SetSwapInterval(interval));
    }
    pub fn get_swap_interval() Error!c_int {
        var interval: c_int = 0;
        try ok_or_fail_err(C.SDL_GL_GetSwapInterval(&interval));
        return interval;
    }
};

pub const GlContext = opaque {
    pub const to_c_ptr = c_opaque_conversions(GlContext, C.struct_SDL_GLContextState).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GlContext, C.struct_SDL_GLContextState).from_c_ptr;
    pub fn get_current() ?*GlContext {
        return @ptrCast(C.SDL_GL_GetCurrentContext());
    }
    pub fn destroy(self: *GlContext) Error!void {
        return ok_or_fail_err(C.SDL_GL_DestroyContext(self.to_c_ptr()));
    }
};

pub const GlAttr = enum(C.SDL_GLAttr) {
    RED_SIZE = C.SDL_GL_RED_SIZE,
    GREEN_SIZE = C.SDL_GL_GREEN_SIZE,
    BLUE_SIZE = C.SDL_GL_BLUE_SIZE,
    ALPHA_SIZE = C.SDL_GL_ALPHA_SIZE,
    BUFFER_SIZE = C.SDL_GL_BUFFER_SIZE,
    DOUBLEBUFFER = C.SDL_GL_DOUBLEBUFFER,
    DEPTH_SIZE = C.SDL_GL_DEPTH_SIZE,
    STENCIL_SIZE = C.SDL_GL_STENCIL_SIZE,
    ACCUM_RED_SIZE = C.SDL_GL_ACCUM_RED_SIZE,
    ACCUM_GREEN_SIZE = C.SDL_GL_ACCUM_GREEN_SIZE,
    ACCUM_BLUE_SIZE = C.SDL_GL_ACCUM_BLUE_SIZE,
    ACCUM_ALPHA_SIZE = C.SDL_GL_ACCUM_ALPHA_SIZE,
    STEREO = C.SDL_GL_STEREO,
    MULTISAMPLE_BUFFERS = C.SDL_GL_MULTISAMPLEBUFFERS,
    MULTISAMPLE_SAMPLES = C.SDL_GL_MULTISAMPLESAMPLES,
    ACCELERATED_VISUAL = C.SDL_GL_ACCELERATED_VISUAL,
    RETAINED_BACKING = C.SDL_GL_RETAINED_BACKING,
    CONTEXT_MAJOR_VERSION = C.SDL_GL_CONTEXT_MAJOR_VERSION,
    CONTEXT_MINOR_VERSION = C.SDL_GL_CONTEXT_MINOR_VERSION,
    CONTEXT_FLAGS = C.SDL_GL_CONTEXT_FLAGS,
    CONTEXT_PROFILE_FLAGS = C.SDL_GL_CONTEXT_PROFILE_MASK,
    SHARE_WITH_CURRENT_CONTEXT = C.SDL_GL_SHARE_WITH_CURRENT_CONTEXT,
    FRAMEBUFFER_SRGB_CAPABLE = C.SDL_GL_FRAMEBUFFER_SRGB_CAPABLE,
    CONTEXT_RELEASE_BEHAVIOR = C.SDL_GL_CONTEXT_RELEASE_BEHAVIOR,
    CONTEXT_RESET_NOTIFICATION = C.SDL_GL_CONTEXT_RESET_NOTIFICATION,
    CONTEXT_NO_ERROR = C.SDL_GL_CONTEXT_NO_ERROR,
    FLOAT_BUFFERS = C.SDL_GL_FLOATBUFFERS,
    EglPLATFORM = C.SDL_GL_EGL_PLATFORM,

    pub const to_c = c_enum_conversions(GlAttr, C.SDL_GLAttr).to_c;
    pub const from_c = c_enum_conversions(GlAttr, C.SDL_GLAttr).from_c;
};

// VERIFY(rule 7): replace the invalid `null` group argument with SimpleFlags
// and non-exhaustive enums.
pub const GlAttrProfileFlags = Root.Flags.SimpleFlags(c_uint, enum(c_uint) {
    CORE = C.SDL_GL_CONTEXT_PROFILE_CORE,
    COMPATIBILITY = C.SDL_GL_CONTEXT_PROFILE_COMPATIBILITY,
    ES = C.SDL_GL_CONTEXT_PROFILE_ES,
    _,
});

pub const GlAttrContextFlags = Root.Flags.SimpleFlags(c_uint, enum(c_uint) {
    DEBUG = C.SDL_GL_CONTEXT_DEBUG_FLAG,
    FORWARD_COMPATIBLE = C.SDL_GL_CONTEXT_FORWARD_COMPATIBLE_FLAG,
    ROBUST_ACCESS = C.SDL_GL_CONTEXT_ROBUST_ACCESS_FLAG,
    RESET_ISOLATION = C.SDL_GL_CONTEXT_RESET_ISOLATION_FLAG,
    _,
});

pub const GlAttrReleaseFlags = Root.Flags.SimpleFlags(c_uint, enum(c_uint) {
    NONE = C.SDL_GL_CONTEXT_RELEASE_BEHAVIOR_NONE,
    FLUSH = C.SDL_GL_CONTEXT_RELEASE_BEHAVIOR_FLUSH,
    _,
});

pub const GlAttrResetFlags = Root.Flags.SimpleFlags(c_uint, enum(c_uint) {
    NO_NOTIFICATION = C.SDL_GL_CONTEXT_RESET_NO_NOTIFICATION,
    LOSE_CONTEXT = C.SDL_GL_CONTEXT_RESET_LOSE_CONTEXT,
    _,
});

pub const GlProfile = struct {
    raw: C.SDL_GLProfile,
};

pub const GlContextFlag = struct {
    raw: C.SDL_GLContextFlag,
};

pub const GlContextReleaseFlag = struct {
    raw: C.SDL_GLContextReleaseFlag,
};

pub const GlContextResetNotification = struct {
    raw: C.SDL_GLContextResetNotification,
};

pub const EglDisplay = opaque {};
pub const EglConfig = opaque {};
pub const EglSurface = opaque {};
pub const EglAttr = struct {
    raw: C.SDL_EGLAttrib,
};
pub const EglInt = struct {
    raw: C.SDL_EGLint,
};
// pub const SDL_EGLAttribArrayCallback = ?*const fn (?*anyopaque) callconv(.c) [*c]SDL_EGLAttrib;
// pub const SDL_EGLIntArrayCallback = ?*const fn (?*anyopaque, SDL_EGLDisplay, SDL_EGLConfig) callconv(.c) [*c]SDL_EGLint;

pub const Renderer = opaque {
    pub const to_c_ptr = c_opaque_conversions(Renderer, C.SDL_Renderer).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Renderer, C.SDL_Renderer).from_c_ptr;

    pub fn get_driver_count() c_int {
        return C.SDL_GetNumRenderDrivers();
    }
    pub fn get_driver_name(index: c_int) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetRenderDriver(index));
    }
    pub fn create_renderer_with_properties(props_id: PropertiesID) Error!*Renderer {
        return ptr_cast_or_fail_err(*Renderer, C.SDL_CreateRendererWithProperties(props_id.id));
    }
    pub fn create_software_renderer(surface: *Surface) Error!*Renderer {
        return ptr_cast_or_fail_err(*Renderer, C.SDL_CreateSoftwareRenderer(@ptrCast(@alignCast(surface))));
    }
    pub fn get_window(self: *Renderer) Error!*Window {
        return ptr_cast_or_null_err(*Window, C.SDL_GetRenderWindow(self.to_c_ptr()));
    }
    pub fn get_name(self: *Renderer) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetRendererName(self.to_c_ptr()));
    }
    pub fn get_properties_id(self: *Renderer) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetRendererProperties(self.to_c_ptr())) };
    }
    pub fn get_true_output_size(self: *Renderer) Error!Vec2i {
        var size = Vec2i{};
        try ok_or_null_err(C.SDL_GetRenderOutputSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn get_adjusted_output_size(self: *Renderer) Error!Vec2i {
        var size = Vec2i{};
        try ok_or_null_err(C.SDL_GetCurrentRenderOutputSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn create_texture(self: *Renderer, format: PixelFormat, access_mode: TextureAccessMode, size: Vec2i) Error!*Texture {
        return ptr_cast_or_fail_err(*Texture, C.SDL_CreateTexture(self.to_c_ptr(), format.to_c(), access_mode.to_c(), size.x, size.y));
    }
    pub fn create_texture_from_surface(self: *Renderer, surface: *Surface) Error!*Texture {
        return ptr_cast_or_fail_err(*Texture, C.SDL_CreateTextureFromSurface(self.to_c_ptr(), @ptrCast(@alignCast(surface))));
    }
    pub fn create_texture_with_properties(self: *Renderer, props_id: PropertiesID) Error!*Texture {
        return ptr_cast_or_fail_err(*Texture, C.SDL_CreateTextureWithProperties(self.to_c_ptr(), props_id.id));
    }
    pub fn set_texture_target(self: *Renderer, texture: *Texture) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderTarget(self.to_c_ptr(), texture.to_c_ptr()));
    }
    pub fn clear_texture_target(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderTarget(self.to_c_ptr(), null));
    }
    pub fn get_texture_target(self: *Renderer) Error!*Texture {
        return ptr_cast_or_null_err(*Texture, C.SDL_GetRenderTarget(self.to_c_ptr()));
    }
    pub fn set_logical_presentation(self: *Renderer, presentation: LogicalPresentation) Error!void {
        // VERIFY: SDL_SetRenderLogicalPresentation takes width/height by value,
        // unlike the getter which uses out-pointers.
        return ok_or_fail_err(C.SDL_SetRenderLogicalPresentation(self.to_c_ptr(), presentation.size.x, presentation.size.y, presentation.mode.to_c()));
    }
    pub fn get_logical_presentation(self: *Renderer) Error!LogicalPresentation {
        var pres = LogicalPresentation{};
        try ok_or_null_err(C.SDL_GetRenderLogicalPresentation(self.to_c_ptr(), &pres.size.x, &pres.size.y, @ptrCast(@alignCast(&pres.mode))));
        return pres;
    }
    pub fn get_logical_presentation_rect(self: *Renderer) Error!RectF {
        var rect = RectF{};
        try ok_or_null_err(C.SDL_GetRenderLogicalPresentationRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn render_coords_from_window(self: *Renderer, window_pos: Vec2f) Error!Vec2f {
        var vec = Vec2f{};
        try ok_or_fail_err(C.SDL_RenderCoordinatesFromWindow(self.to_c_ptr(), window_pos.x, window_pos.y, &vec.x, &vec.y));
        return vec;
    }
    pub fn render_coords_to_window(self: *Renderer, render_pos: Vec2f) Error!Vec2f {
        var vec = Vec2f{};
        try ok_or_fail_err(C.SDL_RenderCoordinatesToWindow(self.to_c_ptr(), render_pos.x, render_pos.y, &vec.x, &vec.y));
        return vec;
    }
    pub fn set_viewport(self: *Renderer, rect: Rect) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderViewport(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
    }
    pub fn clear_viewport(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderViewport(self.to_c_ptr(), null));
    }
    pub fn get_viewport(self: *Renderer) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetRenderViewport(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn viewport_is_set(self: *Renderer) bool {
        return C.SDL_RenderViewportSet(self.to_c_ptr());
    }
    pub fn get_safe_area(self: *Renderer) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetRenderSafeArea(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn set_clip_rect(self: *Renderer, rect: Rect) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderClipRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
    }
    pub fn clear_clip_rect(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderClipRect(self.to_c_ptr(), null));
    }
    pub fn get_clip_rect(self: *Renderer) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetRenderClipRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn clip_rect_is_set(self: *Renderer) bool {
        return C.SDL_RenderClipEnabled(self.to_c_ptr());
    }
    pub fn set_render_scale(self: *Renderer, scale: Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderScale(self.to_c_ptr(), scale.x, scale.y));
    }
    pub fn get_render_scale(self: *Renderer) Error!Vec2f {
        var vec = Vec2f{};
        try ok_or_null_err(C.SDL_GetRenderScale(self.to_c_ptr(), &vec.x, &vec.y));
        return vec;
    }
    pub fn set_draw_color(self: *Renderer, color: Color) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderDrawColor(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B), color.get(.A)));
    }
    pub fn set_draw_color_float(self: *Renderer, color: FColor) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderDrawColorFloat(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B), color.get(.A)));
    }
    pub fn get_draw_color(self: *Renderer) Error!Color {
        var r: u8 = 0;
        var g: u8 = 0;
        var b: u8 = 0;
        var a: u8 = 0;
        try ok_or_null_err(C.SDL_GetRenderDrawColor(self.to_c_ptr(), &r, &g, &b, &a));
        return Color.new(.{ .R = r, .G = g, .B = b, .A = a });
    }
    pub fn get_draw_color_float(self: *Renderer) Error!FColor {
        var r: f32 = 0;
        var g: f32 = 0;
        var b: f32 = 0;
        var a: f32 = 0;
        try ok_or_null_err(C.SDL_GetRenderDrawColorFloat(self.to_c_ptr(), &r, &g, &b, &a));
        return FColor.new(.{ .R = r, .G = g, .B = b, .A = a });
    }
    pub fn set_draw_color_scale(self: *Renderer, scale: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderColorScale(self.to_c_ptr(), scale));
    }
    pub fn get_draw_color_scale(self: *Renderer) Error!f32 {
        var scale: f32 = 0.0;
        try ok_or_null_err(C.SDL_GetRenderColorScale(self.to_c_ptr(), &scale));
        return scale;
    }
    pub fn set_draw_blend_mode(self: *Renderer, mode: BlendMode) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderDrawBlendMode(self.to_c_ptr(), mode.mode));
    }
    pub fn get_draw_blend_mode(self: *Renderer) Error!BlendMode {
        var mode: u32 = 0;
        try ok_or_null_err(C.SDL_GetRenderDrawBlendMode(self.to_c_ptr(), &mode));
        return BlendMode{ .mode = mode };
    }
    pub fn draw_clear_fill(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_RenderClear(self.to_c_ptr()));
    }
    pub fn draw_point(self: *Renderer, point: *const Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_RenderPoint(self.to_c_ptr(), point.x, point.y));
    }
    pub fn draw_many_points(self: *Renderer, points: []const Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_RenderPoints(self.to_c_ptr(), @ptrCast(@alignCast(points.ptr)), @intCast(points.len)));
    }
    pub fn draw_line(self: *Renderer, point_a: *const Vec2f, point_b: *const Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_RenderLine(self.to_c_ptr(), point_a.x, point_a.y, point_b.x, point_b.y));
    }
    pub fn draw_many_lines(self: *Renderer, points: []const Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_RenderLines(self.to_c_ptr(), @ptrCast(@alignCast(points.ptr)), @intCast(points.len)));
    }
    pub fn draw_rect_outline(self: *Renderer, rect: *const RectF) Error!void {
        return ok_or_fail_err(C.SDL_RenderRect(self.to_c_ptr(), @ptrCast(@alignCast(rect))));
    }
    pub fn draw_many_rect_outlines(self: *Renderer, rects: []const RectF) Error!void {
        // VERIFY: this used SDL_RenderLines, which interprets the array as
        // points instead of rectangles.
        return ok_or_fail_err(C.SDL_RenderRects(self.to_c_ptr(), @ptrCast(@alignCast(rects.ptr)), @intCast(rects.len)));
    }
    pub fn draw_rect_filled(self: *Renderer, rect: *const RectF) Error!void {
        return ok_or_fail_err(C.SDL_RenderFillRect(self.to_c_ptr(), @ptrCast(@alignCast(rect))));
    }
    pub fn draw_many_rects_filled(self: *Renderer, rects: []const RectF) Error!void {
        // VERIFY: this used SDL_RenderLines, which interprets the array as
        // points instead of filled rectangles.
        return ok_or_fail_err(C.SDL_RenderFillRects(self.to_c_ptr(), @ptrCast(@alignCast(rects.ptr)), @intCast(rects.len)));
    }
    pub fn draw_texture_rect(self: *Renderer, texture: *Texture, tex_rect: FArea, target_rect: FArea) Error!void {
        return ok_or_fail_err(C.SDL_RenderTexture(self.to_c_ptr(), texture.to_c_ptr(), @ptrCast(@alignCast(tex_rect.rect_ptr)), @ptrCast(@alignCast(target_rect.rect_ptr))));
    }
    // VERIFY: pass the wrapped rect pointers through rect_ptr instead of
    // bit-casting the FArea values themselves, and convert the FlipMode wrapper
    // to the C enum before the call.
    pub fn draw_texture_rect_rotated(self: *Renderer, texture: *Texture, tex_rect: FArea, target_rect: FArea, angle_deg: f32, pivot: ?*const Vec2f, flip: FlipMode) Error!void {
        return ok_or_fail_err(C.SDL_RenderTextureRotated(self.to_c_ptr(), texture.to_c_ptr(), @ptrCast(@alignCast(tex_rect.rect_ptr)), @ptrCast(@alignCast(target_rect.rect_ptr)), @floatCast(angle_deg), @ptrCast(@alignCast(pivot)), flip.to_c()));
    }
    pub fn draw_texture_rect_affine(self: *Renderer, texture: *Texture, tex_rect: FArea, target_top_left: ?*const Vec2f, target_top_right: ?*const Vec2f, target_bot_left: ?*const Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_RenderTextureAffine(self.to_c_ptr(), texture.to_c_ptr(), @ptrCast(@alignCast(tex_rect.rect_ptr)), @ptrCast(@alignCast(target_top_left)), @ptrCast(@alignCast(target_top_right)), @ptrCast(@alignCast(target_bot_left))));
    }
    pub fn draw_texture_rect_tiled(self: *Renderer, texture: *Texture, tex_rect: ?*const RectF, tex_scale: f32, target_rect: ?*const RectF) Error!void {
        return ok_or_fail_err(C.SDL_RenderTextureTiled(self.to_c_ptr(), texture.to_c_ptr(), @ptrCast(@alignCast(tex_rect)), tex_scale, @ptrCast(@alignCast(target_rect))));
    }
    pub fn draw_texture_rect_nine_patch(self: *Renderer, texture: *Texture, tex_nine_patch: NinePatchF, edge_scale: f32, target_rect: ?*const RectF) Error!void {
        // VERIFY: NinePatchF exposes the rect pointer as rect_ptr.
        return ok_or_fail_err(C.SDL_RenderTexture9Grid(self.to_c_ptr(), texture.to_c_ptr(), @ptrCast(@alignCast(tex_nine_patch.rect_ptr)), tex_nine_patch.left, tex_nine_patch.right, tex_nine_patch.top, tex_nine_patch.bottom, edge_scale, @ptrCast(@alignCast(target_rect))));
    }
    pub fn draw_vertices_as_triangles(self: *Renderer, texture: ?*Texture, vertices: []const Vertex) Error!void {
        return ok_or_fail_err(C.SDL_RenderGeometry(self.to_c_ptr(), @ptrCast(@alignCast(texture)), @ptrCast(@alignCast(vertices.ptr)), @intCast(vertices.len), null, 0));
    }
    pub fn draw_indexed_vertices_as_triangles(self: *Renderer, texture: ?*Texture, vertices: []const Vertex, indices: []const c_int) Error!void {
        return ok_or_fail_err(C.SDL_RenderGeometry(self.to_c_ptr(), @ptrCast(@alignCast(texture)), @ptrCast(@alignCast(vertices.ptr)), @intCast(vertices.len), @ptrCast(@alignCast(indices.ptr)), @intCast(indices.len)));
    }
    // VERIFY: pos_start/color_start/tex_coord_start are already many-item
    // pointers; they have no .ptr field.
    pub fn draw_vertices_as_triangles_raw(self: *Renderer, texture: ?*Texture, pos_start: [*]const Vec2f, pos_stride: c_int, color_start: [*]const FColor, color_stride: c_int, tex_coord_start: [*]const Vec2f, tex_coord_stride: c_int, vertex_count: c_int) Error!void {
        return ok_or_fail_err(C.SDL_RenderGeometryRaw(self.to_c_ptr(), @ptrCast(@alignCast(texture)), @ptrCast(@alignCast(pos_start)), pos_stride, @ptrCast(@alignCast(color_start)), color_stride, @ptrCast(@alignCast(tex_coord_start)), tex_coord_stride, vertex_count, null, 0, IndexType.U8.to_c()));
    }
    pub fn draw_indexed_vertices_as_triangles_raw(self: *Renderer, texture: ?*Texture, pos_start: [*]const Vec2f, pos_stride: c_int, color_start: [*]const FColor, color_stride: c_int, tex_coord_start: [*]const Vec2f, tex_coord_stride: c_int, vertex_count: c_int, index_start: *anyopaque, index_count: c_int, index_type: IndexType) Error!void {
        return ok_or_fail_err(C.SDL_RenderGeometryRaw(self.to_c_ptr(), @ptrCast(@alignCast(texture)), @ptrCast(@alignCast(pos_start)), pos_stride, @ptrCast(@alignCast(color_start)), color_stride, @ptrCast(@alignCast(tex_coord_start)), tex_coord_stride, vertex_count, @ptrCast(@alignCast(index_start)), index_count, index_type.to_c()));
    }
    pub fn draw_debug_text(self: *Renderer, pos: Vec2f, text: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_RenderDebugText(self.to_c_ptr(), pos.x, pos.y, @ptrCast(@alignCast(text))));
    }
    pub fn draw_debug_text_formatted(self: *Renderer, pos: Vec2f, format: [*:0]const u8, args: anytype) Error!void {
        return ok_or_fail_err(@call(.auto, C.SDL_RenderDebugText, .{ self.to_c_ptr(), pos.x, pos.y, @as([*c]const u8, @ptrCast(@alignCast(format))) } ++ args));
    }
    pub fn read_pixels_rect(self: *Renderer, rect: Rect) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_RenderReadPixels(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
    }
    pub fn read_pixels_all(self: *Renderer) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_RenderReadPixels(self.to_c_ptr(), null));
    }
    pub fn present(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_RenderPresent(self.to_c_ptr()));
    }
    pub fn destroy(self: *Renderer) void {
        C.SDL_DestroyRenderer(self.to_c_ptr());
    }
    pub fn flush(self: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_FlushRenderer(self.to_c_ptr()));
    }
    pub fn get_metal_layer(self: *Renderer) Error!*MetalLayer {
        return ptr_cast_or_null_err(*MetalLayer, C.SDL_GetRenderMetalLayer(self.to_c_ptr()));
    }
    pub fn get_metal_command_encoder(self: *Renderer) Error!*MetalCommandEncoder {
        return ptr_cast_or_null_err(*MetalCommandEncoder, C.SDL_GetRenderMetalCommandEncoder(self.to_c_ptr()));
    }
    pub fn add_vulkan_semaphores(self: *Renderer, wait_stage_mask: u32, wait_semaphore: i64, signal_semaphore: i64) Error!void {
        return ok_or_fail_err(C.SDL_AddVulkanRenderSemaphores(self.to_c_ptr(), wait_stage_mask, wait_semaphore, signal_semaphore));
    }
    pub fn set_vsync(self: *Renderer, v_sync: VSync) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderVSync(self.to_c_ptr(), v_sync.to_c()));
    }
    pub fn get_vsync(self: *Renderer) Error!VSync {
        var val: c_int = 0;
        try ok_or_null_err(C.SDL_GetRenderVSync(self.to_c_ptr(), &val));
        return VSync.from_c(val);
    }

    pub const SOFTWARE_RENDERER_NAME = C.SDL_SOFTWARE_RENDERER;
    pub const DEBUG_TEXT_FONT_PX_SIZE = C.SDL_DEBUG_TEXT_FONT_CHARACTER_SIZE;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_RENDERER_CREATE_NAME_STRING);
        pub const WINDOW = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_WINDOW_POINTER);
        pub const SURFACE = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_SURFACE_POINTER);
        pub const OUTPUT_COLORSPACE = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_SURFACE_POINTER);
        pub const PRESENT_VSYNC = Property.new(.INTEGER, C.SDL_PROP_RENDERER_CREATE_PRESENT_VSYNC_NUMBER);
        pub const VULKAN_INSTANCE = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_VULKAN_INSTANCE_POINTER);
        pub const VULKAN_SURFACE = Property.new(.INTEGER, C.SDL_PROP_RENDERER_CREATE_VULKAN_SURFACE_NUMBER);
        pub const VULKAN_PHYSICAL_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_VULKAN_PHYSICAL_DEVICE_POINTER);
        pub const VULKAN_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_CREATE_VULKAN_DEVICE_POINTER);
        pub const VULKAN_GRAPHICS_QUEUE_FAMILY_INDEX = Property.new(.INTEGER, C.SDL_PROP_RENDERER_CREATE_VULKAN_GRAPHICS_QUEUE_FAMILY_INDEX_NUMBER);
        pub const VULKAN_PRESENT_QUEUE_FAMILY_INDEX = Property.new(.INTEGER, C.SDL_PROP_RENDERER_CREATE_VULKAN_PRESENT_QUEUE_FAMILY_INDEX_NUMBER);
    };
    pub const Props = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_RENDERER_NAME_STRING);
        pub const WINDOW = Property.new(.POINTER, C.SDL_PROP_RENDERER_WINDOW_POINTER);
        pub const SURFACE = Property.new(.POINTER, C.SDL_PROP_RENDERER_SURFACE_POINTER);
        pub const VSYNC = Property.new(.INTEGER, C.SDL_PROP_RENDERER_VSYNC_NUMBER);
        pub const MAX_TEXTURE_SIZE = Property.new(.INTEGER, C.SDL_PROP_RENDERER_MAX_TEXTURE_SIZE_NUMBER);
        pub const TEXTURE_FORMATS = Property.new(.POINTER, C.SDL_PROP_RENDERER_TEXTURE_FORMATS_POINTER);
        pub const OUTPUT_COLORSPACE = Property.new(.INTEGER, C.SDL_PROP_RENDERER_OUTPUT_COLORSPACE_NUMBER);
        pub const HDR_ENABLED = Property.new(.INTEGER, C.SDL_PROP_RENDERER_HDR_ENABLED_BOOLEAN);
        pub const SDR_WHITE_POINT = Property.new(.FLOAT, C.SDL_PROP_RENDERER_SDR_WHITE_POINT_FLOAT);
        pub const HDR_HEADROOM = Property.new(.FLOAT, C.SDL_PROP_RENDERER_HDR_HEADROOM_FLOAT);
        pub const D3D9_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D9_DEVICE_POINTER);
        pub const D3D11_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D11_DEVICE_POINTER);
        pub const D3D11_SWAPCHAIN = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D11_SWAPCHAIN_POINTER);
        pub const D3D12_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D12_DEVICE_POINTER);
        pub const D3D12_SWAPCHAIN = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D12_SWAPCHAIN_POINTER);
        pub const D3D12_COMMAND_QUEUE = Property.new(.POINTER, C.SDL_PROP_RENDERER_D3D12_COMMAND_QUEUE_POINTER);
        pub const VULKAN_INSTANCE = Property.new(.POINTER, C.SDL_PROP_RENDERER_VULKAN_INSTANCE_POINTER);
        pub const VULKAN_SURFACE = Property.new(.INTEGER, C.SDL_PROP_RENDERER_VULKAN_SURFACE_NUMBER);
        pub const VULKAN_PHYSICAL_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_VULKAN_PHYSICAL_DEVICE_POINTER);
        pub const VULKAN_DEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_VULKAN_DEVICE_POINTER);
        pub const VULKAN_GRAPHICS_QUEUE_FAMILY_INDEX = Property.new(.INTEGER, C.SDL_PROP_RENDERER_VULKAN_GRAPHICS_QUEUE_FAMILY_INDEX_NUMBER);
        pub const VULKAN_PRESENT_QUEUE_FAMILY_INDEX = Property.new(.INTEGER, C.SDL_PROP_RENDERER_VULKAN_PRESENT_QUEUE_FAMILY_INDEX_NUMBER);
        pub const VULKAN_SWAPCHAIN_IMAGE_COUNT = Property.new(.INTEGER, C.SDL_PROP_RENDERER_VULKAN_SWAPCHAIN_IMAGE_COUNT_NUMBER);
        pub const GpuDEVICE = Property.new(.POINTER, C.SDL_PROP_RENDERER_GPU_DEVICE_POINTER);
    };

    pub fn create_window_and_renderer(title: [:0]const u8, width: c_int, height: c_int, flags: WindowFlags) Error!struct { window: *Window, renderer: *Renderer } {
        var window: ?*C.SDL_Window = null;
        var renderer: ?*C.SDL_Renderer = null;
        try ok_or_fail_err(C.SDL_CreateWindowAndRenderer(title.ptr, width, height, flags.raw, &window, &renderer));
        return .{ .window = @ptrCast(window.?), .renderer = @ptrCast(renderer.?) };
    }
    pub fn create_gpu(device: *GpuDevice, window: ?*Window) Error!*Renderer {
        const window_ptr: ?*C.SDL_Window = if (window) |w| w.to_c_ptr() else null;
        return ptr_cast_or_fail_err(*Renderer, C.SDL_CreateGPURenderer(device.to_c_ptr(), window_ptr));
    }
    pub fn get_gpu_device(renderer: *Renderer) ?*GpuDevice {
        return @ptrCast(C.SDL_GetGPURendererDevice(renderer.to_c_ptr()));
    }
    pub fn render_texture_9_grid_tiled(
        renderer: *Renderer,
        texture: *Texture,
        source: ?*const RectF,
        left_width: f32,
        right_width: f32,
        top_height: f32,
        bottom_height: f32,
        scale: f32,
        dest: ?*const RectF,
        tile_scale: f32,
    ) Error!void {
        const src_ptr: ?*const C.SDL_FRect = if (source) |s| @ptrCast(s) else null;
        const dst_ptr: ?*const C.SDL_FRect = if (dest) |d| @ptrCast(d) else null;
        return ok_or_fail_err(C.SDL_RenderTexture9GridTiled(renderer.to_c_ptr(), texture.to_c_ptr(), src_ptr, left_width, right_width, top_height, bottom_height, scale, dst_ptr, tile_scale));
    }
    pub fn set_texture_address_mode(renderer: *Renderer, u_mode: TextureAddressMode, v_mode: TextureAddressMode) Error!void {
        return ok_or_fail_err(C.SDL_SetRenderTextureAddressMode(renderer.to_c_ptr(), u_mode.to_c(), v_mode.to_c()));
    }
    pub fn get_texture_address_mode(renderer: *Renderer) Error!struct { u: TextureAddressMode, v: TextureAddressMode } {
        var u_mode: C.SDL_TextureAddressMode = undefined;
        var v_mode: C.SDL_TextureAddressMode = undefined;
        try ok_or_fail_err(C.SDL_GetRenderTextureAddressMode(renderer.to_c_ptr(), &u_mode, &v_mode));
        return .{ .u = TextureAddressMode.from_c(u_mode), .v = TextureAddressMode.from_c(v_mode) };
    }
    pub fn render_debug_text_format(renderer: *Renderer, x: f32, y: f32, comptime fmt: [:0]const u8, args: anytype) Error!void {
        return ok_or_fail_err(@call(.auto, C.SDL_RenderDebugTextFormat, .{ renderer.to_c_ptr(), x, y, fmt.ptr } ++ args));
    }
    pub fn set_default_texture_scale_mode(renderer: *Renderer, mode: ScaleMode) Error!void {
        return ok_or_fail_err(C.SDL_SetDefaultTextureScaleMode(renderer.to_c_ptr(), mode.to_c()));
    }
    pub fn get_default_texture_scale_mode(renderer: *Renderer) Error!ScaleMode {
        var mode: C.SDL_ScaleMode = undefined;
        try ok_or_fail_err(C.SDL_GetDefaultTextureScaleMode(renderer.to_c_ptr(), &mode));
        return ScaleMode.from_c(mode);
    }
    pub fn create_gpu_render_state(renderer: *Renderer, info: *const GpuRenderStateCreateInfo) Error!*GpuRenderState {
        return GpuRenderState.create(renderer, info);
    }
    pub fn set_gpu_render_state(renderer: *Renderer, state: ?*GpuRenderState) Error!void {
        const state_ptr: ?*C.SDL_GPURenderState = if (state) |s| s.to_c_ptr() else null;
        return ok_or_fail_err(C.SDL_SetGPURenderState(renderer.to_c_ptr(), state_ptr));
    }
    pub fn destroy_gpu_render_state(state: *GpuRenderState) void {
        state.destroy();
    }
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const TextureWriteBytes = struct {
    bytes: []u8,
    bytes_per_row: c_int,
    texture: ?*Texture,

    pub fn unlock(self: *TextureWriteBytes) void {
        assert(self.texture != null);
        // VERIFY(rule 4.4): pass the C texture pointer, not the wrapper pointer.
        C.SDL_UnlockTexture(self.texture.?.to_c_ptr());
        self.bytes = &.{};
        self.bytes_per_row = 0;
        self.texture = null;
    }
};

pub const BlendMode = struct {
    mode: u32 = 0,

    pub const NONE = BlendMode{ .mode = C.SDL_BLENDMODE_NONE };
    pub const BLEND = BlendMode{ .mode = C.SDL_BLENDMODE_BLEND };
    pub const BLEND_PREMULTIPLIED = BlendMode{ .mode = C.SDL_BLENDMODE_BLEND_PREMULTIPLIED };
    pub const ADD = BlendMode{ .mode = C.SDL_BLENDMODE_ADD };
    pub const ADD_PREMULTIPLIED = BlendMode{ .mode = C.SDL_BLENDMODE_ADD_PREMULTIPLIED };
    pub const MOD = BlendMode{ .mode = C.SDL_BLENDMODE_MOD };
    pub const MUL = BlendMode{ .mode = C.SDL_BLENDMODE_MUL };

    pub fn custom(src_color_factor: BlendFactor, dst_color_factor: BlendFactor, color_operation: BlendOperation, src_alpha_factor: BlendFactor, dst_alpha_factor: BlendFactor, alpha_operation: BlendOperation) BlendMode {
        return BlendMode{ .mode = C.SDL_ComposeCustomBlendMode(src_color_factor.to_c(), dst_color_factor.to_c(), color_operation.to_c(), src_alpha_factor.to_c(), dst_alpha_factor.to_c(), alpha_operation.to_c()) };
    }
};

/// Helper Struct for SDL functions that expect a number of various
/// properties pertaining to a rectangle of pixels
pub const PixelRect = extern struct {
    size: Vec2i,
    ptr: [*]u8,
    bytes_per_row: c_int,
    pixel_format: PixelFormat,
    colorspace: Colorspace = .UNKNOWN,
    optional_color_properties: PropertiesID = PropertiesID.NULL,

    pub fn rect(size: Vec2i, ptr: [*]u8, bytes_per_row: c_int, format: PixelFormat) PixelRect {
        return PixelRect{
            .size = size,
            .ptr = ptr,
            .bytes_per_row = bytes_per_row,
            .pixel_format = format,
        };
    }
    pub fn rect_with_colorspace(size: Vec2i, ptr: [*]u8, bytes_per_row: c_int, format: PixelFormat, colorspace: Colorspace) PixelRect {
        return PixelRect{
            .size = size,
            .ptr = ptr,
            .bytes_per_row = bytes_per_row,
            .pixel_format = format,
            .colorspace = colorspace,
        };
    }
    pub fn rect_with_colorspace_and_props(size: Vec2i, ptr: [*]u8, bytes_per_row: c_int, format: PixelFormat, colorspace: Colorspace, properties: PropertiesID) PixelRect {
        return PixelRect{
            .size = size,
            .ptr = ptr,
            .bytes_per_row = bytes_per_row,
            .pixel_format = format,
            .colorspace = colorspace,
            .optional_color_properties = properties,
        };
    }

    pub fn convert_pixels(src: PixelRect, dst: PixelRect) Error!void {
        assert(src.size.x == dst.size.x and src.size.y == dst.size.y);
        return ok_or_fail_err(C.SDL_ConvertPixels(src.size.x, src.size.y, src.pixel_format.to_c(), src.ptr, src.bytes_per_row, dst.pixel_format.to_c(), dst.ptr, dst.bytes_per_row));
    }
    pub fn convert_pixels_and_colorspace(src: PixelRect, dst: PixelRect) Error!void {
        assert(src.size.x == dst.size.x and src.size.y == dst.size.y);
        return ok_or_fail_err(C.SDL_ConvertPixelsAndColorspace(src.size.x, src.size.y, src.pixel_format.to_c(), src.colorspace.to_c(), src.optional_color_properties.id, src.ptr, src.bytes_per_row, dst.pixel_format.to_c(), dst.colorspace.to_c(), dst.optional_color_properties.id, dst.ptr, dst.bytes_per_row));
    }
    pub fn premultiply_alpha(src: PixelRect, dst: PixelRect, linear: bool) Error!void {
        assert(src.size.x == dst.size.x and src.size.y == dst.size.y);
        return ok_or_fail_err(C.SDL_PremultiplyAlpha(src.size.x, src.size.y, src.pixel_format.to_c(), src.ptr, src.bytes_per_row, dst.pixel_format.to_c(), dst.ptr, dst.bytes_per_row, linear));
    }
};

pub const Surface = extern struct {
    flags: SurfaceFlags = .blank(),
    format: PixelFormat = .UNKNOWN,
    size: Vec2i,
    bytes_per_row: c_int = 0,
    pixel_data: ?*anyopaque = null,
    refcount: AtomicInt = .{ .val = 0 },
    _reserved: ?*anyopaque = null,

    pub const to_c_ptr = c_non_opaque_conversions(Surface, C.SDL_Surface).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Surface, C.SDL_Surface).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Surface, C.SDL_Surface).to_c;
    pub const from_c = c_non_opaque_conversions(Surface, C.SDL_Surface).from_c;

    pub fn pixel_byte_slice(self: *Surface) []u8 {
        if (self.pixel_data == null) return Utils.invalid_slice(u8);
        const ptr: [*]u8 = @ptrCast(@alignCast(self.pixel_data.?));
        const px_size: c_uint = self.format.bytes_per_pixel_uint();
        const total_size = @as(c_uint, @intCast(self.size.component_mult())) * px_size;
        return ptr[0..total_size];
    }
    pub fn pixel_slice(self: *Surface) []u8 {
        if (self.pixel_data == null) return Utils.invalid_slice(u8);
        const ptr: [*]u8 = @ptrCast(@alignCast(self.pixel_data.?));
        const px_size: c_uint = self.format.bytes_per_pixel_uint();
        const total_size = @as(c_uint, @intCast(self.size.component_mult())) * px_size;
        return ptr[0..total_size];
    }

    pub fn create_surface(size: Vec2i, format: PixelFormat) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_CreateSurface(size.x, size.y, format.to_c()));
    }
    pub fn create_surface_from(size: Vec2i, format: PixelFormat, pixel_data: [*]u8, bytes_per_row: c_int) Error!*Surface {
        // VERIFY: this called SDL_CreateSurface with the argument list of
        // SDL_CreateSurfaceFrom.
        return ptr_cast_or_fail_err(*Surface, C.SDL_CreateSurfaceFrom(size.x, size.y, format.to_c(), @ptrCast(@alignCast(pixel_data)), bytes_per_row));
    }
    pub fn destroy(self: *Surface) void {
        C.SDL_DestroySurface(self.to_c_ptr());
    }
    pub fn get_properties(self: *Surface) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetSurfaceProperties(self.to_c_ptr())) };
    }
    pub fn set_colorspace(self: *Surface, colorspace: Colorspace) Error!void {
        try ok_or_fail_err(C.SDL_SetSurfaceColorspace(self.to_c_ptr(), colorspace.to_c()));
    }
    pub fn get_colorspace(self: *Surface) Colorspace {
        return Colorspace.from_c(C.SDL_GetSurfaceColorspace(self.to_c_ptr()));
    }
    pub fn create_color_palette(self: *Surface) Error!*ColorPalette {
        return ptr_cast_or_fail_err(*ColorPalette, C.SDL_CreateSurfacePalette(self.to_c_ptr()));
    }
    // VERIFY(rule 5): ColorPalette is opaque and cannot be passed by value.
    pub fn set_color_palette(self: *Surface, palette: *ColorPalette) Error!void {
        try ok_or_fail_err(C.SDL_SetSurfacePalette(self.to_c_ptr(), palette.to_c_ptr()));
    }
    pub fn get_color_palette(self: *Surface) Error!*ColorPalette {
        return ptr_cast_or_null_err(*ColorPalette, C.SDL_GetSurfacePalette(self.to_c_ptr()));
    }
    pub fn add_alternate_surface(self: *Surface, alternate: *Surface) Error!void {
        try ok_or_fail_err(C.SDL_AddSurfaceAlternateImage(self.to_c_ptr(), alternate.to_c_ptr()));
    }
    pub fn has_alternate_surfaces(self: *Surface) bool {
        return C.SDL_SurfaceHasAlternateImages(self.to_c_ptr());
    }
    pub fn get_all_alternate_surfaces(self: *Surface) Error!SurfaceList {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]*Surface, C.SDL_GetSurfaceImages(self.to_c_ptr(), &len));
        return SurfaceList{ .list = ptr[0..@intCast(len)] };
    }
    pub fn remove_all_alternate_surfaces(self: *Surface) Error!void {
        // VERIFY: SDL_RemoveSurfaceAlternateImages returns void.
        C.SDL_RemoveSurfaceAlternateImages(self.to_c_ptr());
    }
    pub fn lock(self: *Surface) Error!void {
        return ok_or_fail_err(C.SDL_LockSurface(self.to_c_ptr()));
    }
    pub fn unlock(self: *Surface) Error!void {
        // VERIFY: SDL_UnlockSurface returns void.
        C.SDL_UnlockSurface(self.to_c_ptr());
    }
    pub fn load_from_bmp_file(bmp_path: [*:0]const u8) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadBMP(bmp_path));
    }
    pub fn save_to_bmp_file(self: *Surface, bmp_path: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SaveBMP(self.to_c_ptr(), bmp_path));
    }
    pub fn load_from_bmp_iostream(stream: *IoStream, close_stream: bool) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadBMP_IO(stream.to_c(), close_stream));
    }
    pub fn save_to_bmp_iostream(self: *Surface, stream: *IoStream, close_stream: bool) Error!void {
        return ok_or_fail_err(C.SDL_SaveBMP_IO(self.to_c_ptr(), stream.to_c(), close_stream));
    }
    pub fn set_RLE(self: *Surface, state: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceRLE(self.to_c_ptr(), state));
    }
    pub fn is_RLE_set(self: *Surface) bool {
        return C.SDL_SurfaceHasRLE(self.to_c_ptr());
    }
    pub fn set_color_key(self: *Surface, state: bool, key: u32) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceColorKey(self.to_c_ptr(), state, key));
    }
    pub fn has_color_key(self: *Surface) bool {
        return C.SDL_SurfaceHasColorKey(self.to_c_ptr());
    }
    pub fn get_color_key(self: *Surface) Error!u32 {
        var key: u32 = 0;
        try ok_or_fail_err(C.SDL_GetSurfaceColorKey(self.to_c_ptr(), &key));
        return key;
    }
    pub fn set_color_mod(self: *Surface, color: ColorRGB) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceColorMod(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B)));
    }
    pub fn get_color_mod(self: *Surface) Error!ColorRGB {
        var r: u8 = 0;
        var g: u8 = 0;
        var b: u8 = 0;
        try ok_or_fail_err(C.SDL_GetSurfaceColorMod(self.to_c_ptr(), &r, &g, &b));
        return ColorRGB.new(.{ .R = r, .G = g, .B = b });
    }
    pub fn set_alpha_mod(self: *Surface, alpha: u8) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceAlphaMod(self.to_c_ptr(), alpha));
    }
    pub fn get_alpha_mod(self: *Surface) Error!u8 {
        var alpha: u8 = 0;
        // VERIFY: this called SDL_GetSurfaceColorMod, which reads RGB values,
        // instead of SDL_GetSurfaceAlphaMod.
        try ok_or_fail_err(C.SDL_GetSurfaceAlphaMod(self.to_c_ptr(), &alpha));
        return alpha;
    }
    pub fn set_blend_mode(self: *Surface, mode: BlendMode) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceBlendMode(self.to_c_ptr(), mode.mode));
    }
    pub fn get_blend_mode(self: *Surface) Error!BlendMode {
        var mode: u32 = 0;
        try ok_or_fail_err(C.SDL_GetSurfaceBlendMode(self.to_c_ptr(), &mode));
        return BlendMode{ .mode = mode };
    }
    pub fn set_clip_rect(self: *Surface, rect: Rect) Error!void {
        return ok_or_fail_err(C.SDL_SetSurfaceClipRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
    }
    pub fn get_clip_rect(self: *Surface) Error!Rect {
        var rect = Rect{};
        try ok_or_fail_err(C.SDL_GetSurfaceClipRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn flip(self: *Surface, flip_mode: FlipMode) Error!void {
        return ok_or_fail_err(C.SDL_FlipSurface(self.to_c_ptr(), flip_mode.to_c()));
    }
    pub fn duplicate(self: *Surface) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_DuplicateSurface(self.to_c_ptr()));
    }
    // VERIFY: SDL_ScaleSurface takes an explicit target width/height and a
    // ScaleMode; the old signature passed a float scale ratio as if it were a
    // 2D size.
    pub fn scale_copy(self: *Surface, size: Vec2i, mode: ScaleMode) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_ScaleSurface(self.to_c_ptr(), size.x, size.y, mode.to_c()));
    }
    pub fn convert_to_format(self: *Surface, format: PixelFormat) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_ConvertSurface(self.to_c_ptr(), format.to_c()));
    }
    pub fn convert_to_format_and_colorspace(self: *Surface, format: PixelFormat, optional_palette: ?*ColorPalette, color_space: Colorspace, extra_color_props: PropertiesID) Error!*Surface {
        // VERIFY: this used SDL_ConvertSurface, which has a different signature;
        // the colorspace-aware entry point is SDL_ConvertSurfaceAndColorspace.
        return ptr_cast_or_fail_err(*Surface, C.SDL_ConvertSurfaceAndColorspace(self.to_c_ptr(), format.to_c(), @ptrCast(@alignCast(optional_palette)), color_space.to_c(), extra_color_props.id));
    }
    pub fn premultiply_alpha(self: *Surface, linear: bool) Error!void {
        return ok_or_fail_err(C.SDL_PremultiplySurfaceAlpha(self.to_c_ptr(), linear));
    }
    pub fn clear(self: *Surface, color: FColor) Error!void {
        return ok_or_fail_err(C.SDL_ClearSurface(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B), color.get(.A)));
    }
    pub fn fill_rect(self: *Surface, rect: Rect, color: Color) Error!void {
        // VERIFY: @bitCast rejects the Color wrapper struct even though its raw
        // storage is exactly the Uint32 pixel value SDL expects.
        return ok_or_fail_err(C.SDL_FillSurfaceRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), @bitCast(color.raw)));
    }
    pub fn fill_many_rects(self: *Surface, rects: []const Rect, color: Color) Error!void {
        return ok_or_fail_err(C.SDL_FillSurfaceRects(self.to_c_ptr(), @ptrCast(@alignCast(rects.ptr)), @intCast(rects.len), @bitCast(color.raw)));
    }
    pub fn blit_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurface(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c()));
    }
    pub fn blit_unchecked_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurfaceUnchecked(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c()));
    }
    // VERIFY: the scaled blit entry points are SDL_BlitSurfaceScaled and
    // SDL_BlitSurfaceUncheckedScaled; the unscaled functions do not take a mode.
    pub fn blit_scaled_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea, mode: ScaleMode) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurfaceScaled(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c(), mode.to_c()));
    }
    pub fn blit_scaled_unchecked_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea, mode: ScaleMode) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurfaceUncheckedScaled(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c(), mode.to_c()));
    }
    pub fn copy_stretched_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea, mode: ScaleMode) Error!void {
        return ok_or_fail_err(C.SDL_StretchSurface(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c(), mode.to_c()));
    }
    pub fn blit_tiled_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurfaceTiled(self.to_c_ptr(), area.to_c(), dst.to_c_ptr(), dst_area.to_c()));
    }
    pub fn blit_tiled_scaled_to(self: *Surface, area: IArea, dst: *Surface, dst_area: IArea, scale: Scale) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurfaceTiledWithScale(self.to_c_ptr(), area.to_c(), scale.ratio, scale.mode.to_c(), dst.to_c_ptr(), dst_area.to_c()));
    }
    pub fn blit_nine_patch_to(self: *Surface, nine_patch: NinePatch, dst: *Surface, dst_area: IArea, scale: Scale) Error!void {
        return ok_or_fail_err(C.SDL_BlitSurface9Grid(self.to_c_ptr(), nine_patch.rect_to_c(), nine_patch.left, nine_patch.right, nine_patch.top, nine_patch.bottom, scale.ratio, scale.mode.to_c(), dst.to_c_ptr(), dst_area.to_c()));
    }
    pub fn closest_valid_color_rgb(self: *Surface, color: ColorRGB) PackedColor {
        return PackedColor{ .raw = C.SDL_MapSurfaceRGB(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B)) };
    }
    pub fn closest_valid_color_rgba(self: *Surface, color: Color) PackedColor {
        return PackedColor{ .raw = C.SDL_MapSurfaceRGBA(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B), color.get(.A)) };
    }
    pub fn read_pixel(self: *Surface, pos: Vec2i) Error!Color {
        var r: u8 = 0;
        var g: u8 = 0;
        var b: u8 = 0;
        var a: u8 = 0;
        try ok_or_fail_err(C.SDL_ReadSurfacePixel(self.to_c_ptr(), pos.x, pos.y, &r, &g, &b, &a));
        return Color.new(.{ .R = r, .G = g, .B = b, .A = a });
    }
    pub fn read_pixel_float(self: *Surface, pos: Vec2i) Error!FColor {
        var r: f32 = 0;
        var g: f32 = 0;
        var b: f32 = 0;
        var a: f32 = 0;
        try ok_or_fail_err(C.SDL_ReadSurfacePixelFloat(self.to_c_ptr(), pos.x, pos.y, &r, &g, &b, &a));
        return FColor.new(.{ .R = r, .G = g, .B = b, .A = a });
    }
    pub fn write_pixel(self: *Surface, pos: Vec2i, color: Color) Error!void {
        return ok_or_fail_err(C.SDL_WriteSurfacePixel(self.to_c_ptr(), pos.x, pos.y, color.get(.R), color.get(.G), color.get(.B), color.get(.A)));
    }
    pub fn write_pixel_float(self: *Surface, pos: Vec2i, color: FColor) Error!void {
        return ok_or_fail_err(C.SDL_WriteSurfacePixelFloat(self.to_c_ptr(), pos.x, pos.y, color.get(.R), color.get(.G), color.get(.B), color.get(.A)));
    }

    pub const Props = struct {
        pub const SDR_WHITE_POINT = Property.new(.FLOAT, C.SDL_PROP_SURFACE_SDR_WHITE_POINT_FLOAT);
        pub const HDR_HEADROOM = Property.new(.FLOAT, C.SDL_PROP_SURFACE_HDR_HEADROOM_FLOAT);
        pub const TONEMAP_OPERATOR = Property.new(.STRING, C.SDL_PROP_SURFACE_TONEMAP_OPERATOR_STRING);
        pub const HOTSPOT_X = Property.new(.INTEGER, C.SDL_PROP_SURFACE_HOTSPOT_X_NUMBER);
        pub const HOTSPOT_Y = Property.new(.INTEGER, C.SDL_PROP_SURFACE_HOTSPOT_Y_NUMBER);
    };

    pub fn load_surface(path: [:0]const u8) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadSurface(path.ptr));
    }
    pub fn load_surface_io(stream: *IoStream, close_stream: bool) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadSurface_IO(stream.to_c(), close_stream));
    }
    pub fn load_png(path: [:0]const u8) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadPNG(path.ptr));
    }
    pub fn load_png_io(stream: *IoStream, close_stream: bool) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_LoadPNG_IO(stream.to_c(), close_stream));
    }
    pub fn save_png(surface: *Surface, path: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SavePNG(surface.to_c_ptr(), path.ptr));
    }
    pub fn save_png_io(surface: *Surface, stream: *IoStream, close_stream: bool) Error!void {
        return ok_or_fail_err(C.SDL_SavePNG_IO(surface.to_c_ptr(), stream.to_c(), close_stream));
    }
    pub fn rotate(surface: *Surface, angle: f32) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_RotateSurface(surface.to_c_ptr(), angle));
    }
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const SurfaceList = struct {
    list: []*Surface,

    pub fn free(self: SurfaceList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

pub const Vertex = extern struct {
    position: Vec2f = Vec2f{},
    color: FColor = FColor{},
    tex_coord: Vec2f = Vec2f{},
};

pub const SurfaceFlags = Flags(enum(C.SDL_SurfaceFlags) {
    PREALLOCATED = C.SDL_SURFACE_PREALLOCATED,
    LOCK_NEEDED = C.SDL_SURFACE_LOCK_NEEDED,
    LOCKED = C.SDL_SURFACE_LOCKED,
    SIMD_ALIGNED = C.SDL_SURFACE_SIMD_ALIGNED,
}, enum(C.SDL_SurfaceFlags) { NONE });

pub const TextureAccessMode = enum(c_uint) {
    STATIC = C.SDL_TEXTUREACCESS_STATIC,
    STREAMING = C.SDL_TEXTUREACCESS_STREAMING,
    TARGET = C.SDL_TEXTUREACCESS_TARGET,

    inline fn to_c(self: TextureAccessMode) c_uint {
        return @backingInt(self);
    }
    inline fn from_c(val: c_uint) TextureAccessMode {
        return @fromBackingInt(@intCast(val));
    }
};

pub const TextureWriteSurface = extern struct {
    surface: *Surface,
    texture: ?*Texture,

    pub fn unlock(self: *TextureWriteSurface) void {
        assert(self.texture != null);
        // VERIFY(rule 4.4): pass the C texture pointer, not the wrapper pointer.
        C.SDL_UnlockTexture(self.texture.?.to_c_ptr());
        // VERIFY: the previous `&Surface{}` pointed at a temporary and could not
        // be used as a mutable pointer; invalidate the field instead.
        self.surface = undefined;
        self.texture = null;
    }
};

pub const BlendOperation = enum(c_uint) {
    ADD = C.SDL_BLENDOPERATION_ADD,
    SUBTRACT = C.SDL_BLENDOPERATION_SUBTRACT,
    REV_SUBTRACT = C.SDL_BLENDOPERATION_REV_SUBTRACT,
    MINIMUM = C.SDL_BLENDOPERATION_MINIMUM,
    MAXIMUM = C.SDL_BLENDOPERATION_MAXIMUM,

    inline fn to_c(self: BlendOperation) c_uint {
        return @backingInt(self);
    }
    inline fn from_c(val: c_uint) BlendOperation {
        return @fromBackingInt(@intCast(val));
    }
};
pub const Texture = extern struct {
    format: PixelFormat = .UNKNOWN,
    size: Vec2i = .ZERO,
    /// WARNING: changing this manually may be dangerous if not handled properly
    ref_count: AtomicInt = .{ .val = 0 },
    /// WARNING: changing this manually may be dangerous if not handled properly
    pub fn increment_refs(self: *Texture) c_int {
        return self.ref_count.increment();
    }
    /// WARNING: changing this manually may be dangerous if not handled properly
    pub fn decrement_refs(self: *Texture) bool {
        return self.ref_count.decrement() == 1;
    }

    pub const to_c_ptr = c_non_opaque_conversions(Texture, C.SDL_Texture).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Texture, C.SDL_Texture).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Texture, C.SDL_Texture).to_c;
    pub const from_c = c_non_opaque_conversions(Texture, C.SDL_Texture).from_c;

    pub fn destroy(self: *Texture) void {
        C.SDL_DestroyTexture(self.to_c_ptr());
    }

    pub fn get_properties(self: *Texture) PropertiesID {
        // VERIFY: the C function returns an SDL_PropertiesID integer, not the
        // wrapper struct.
        return PropertiesID{ .id = C.SDL_GetTextureProperties(self.to_c_ptr()) };
    }
    pub fn get_renderer(self: *Texture) Error!*Renderer {
        // VERIFY: this called SDL_GetTextureProperties instead of
        // SDL_GetRendererFromTexture.
        return ptr_cast_or_null_err(*Renderer, C.SDL_GetRendererFromTexture(self.to_c_ptr()));
    }
    // VERIFY: SDL_GetTextureSize returns f32 dimensions, not c_int.
    pub fn get_size(self: *Texture) Error!Vec2f {
        var size = Vec2f{};
        try ok_or_null_err(C.SDL_GetTextureSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn set_color_mod(self: *Texture, color: ColorRGB) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureColorMod(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B)));
    }
    pub fn set_color_mod_float(self: *Texture, color: FColorRGB) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureColorModFloat(self.to_c_ptr(), color.get(.R), color.get(.G), color.get(.B)));
    }
    pub fn get_color_mod(self: *Texture) Error!ColorRGB {
        var r: u8 = 0;
        var g: u8 = 0;
        var b: u8 = 0;
        try ok_or_null_err(C.SDL_GetTextureColorMod(self.to_c_ptr(), &r, &g, &b));
        return ColorRGB.new(.{ .R = r, .G = g, .B = b });
    }
    pub fn get_color_mod_float(self: *Texture) Error!FColorRGB {
        var r: f32 = 0;
        var g: f32 = 0;
        var b: f32 = 0;
        try ok_or_null_err(C.SDL_GetTextureColorModFloat(self.to_c_ptr(), &r, &g, &b));
        return FColorRGB.new(.{ .R = r, .G = g, .B = b });
    }
    pub fn set_alpha_mod(self: *Texture, alpha: u8) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureAlphaMod(self.to_c_ptr(), alpha));
    }
    pub fn set_alpha_mod_float(self: *Texture, alpha: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureAlphaModFloat(self.to_c_ptr(), alpha));
    }
    pub fn get_alpha_mod(self: *Texture) Error!u8 {
        var alpha: u8 = 0;
        try ok_or_null_err(C.SDL_GetTextureAlphaMod(self.to_c_ptr(), &alpha));
        return alpha;
    }
    pub fn get_alpha_mod_float(self: *Texture) Error!f32 {
        var alpha: f32 = 0.0;
        try ok_or_null_err(C.SDL_GetTextureAlphaModFloat(self.to_c_ptr(), &alpha));
        return alpha;
    }
    pub fn set_blend_mode(self: *Texture, blend_mode: BlendMode) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureBlendMode(self.to_c_ptr(), blend_mode.mode));
    }
    pub fn get_blend_mode(self: *Texture) Error!BlendMode {
        var mode: u32 = 0;
        try ok_or_null_err(C.SDL_GetTextureBlendMode(self.to_c_ptr(), &mode));
        return BlendMode{ .mode = mode };
    }
    pub fn set_scale_mode(self: *Texture, scale_mode: ScaleMode) Error!void {
        return ok_or_fail_err(C.SDL_SetTextureScaleMode(self.to_c_ptr(), scale_mode.to_c()));
    }
    pub fn get_scale_mode(self: *Texture) Error!ScaleMode {
        var mode: c_int = 0;
        try ok_or_null_err(C.SDL_GetTextureScaleMode(self.to_c_ptr(), &mode));
        return ScaleMode.from_c(mode);
    }
    pub fn update_texture(self: *Texture, raw_pixel_data: []const u8, bytes_per_row: c_int) Error!void {
        return ok_or_fail_err(C.SDL_UpdateTexture(self.to_c_ptr(), null, raw_pixel_data.ptr, bytes_per_row));
    }
    pub fn update_texture_rect(self: *Texture, rect: Rect, raw_pixel_data: []const u8, bytes_per_row: c_int) Error!void {
        return ok_or_fail_err(C.SDL_UpdateTexture(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), raw_pixel_data.ptr, bytes_per_row));
    }
    pub fn update_YUV_texture(self: *Texture, y_plane_data: []const u8, bytes_per_y_row: c_int, u_plane_data: []const u8, bytes_per_u_row: c_int, v_plane_data: []const u8, bytes_per_v_row: c_int) Error!void {
        return ok_or_fail_err(C.SDL_UpdateYUVTexture(self.to_c_ptr(), null, y_plane_data.ptr, bytes_per_y_row, u_plane_data.ptr, bytes_per_u_row, v_plane_data.ptr, bytes_per_v_row));
    }
    pub fn update_YUV_texture_rect(self: *Texture, rect: Rect, y_plane_data: []const u8, bytes_per_y_row: c_int, u_plane_data: []const u8, bytes_per_u_row: c_int, v_plane_data: []const u8, bytes_per_v_row: c_int) Error!void {
        return ok_or_fail_err(C.SDL_UpdateYUVTexture(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), y_plane_data.ptr, bytes_per_y_row, u_plane_data.ptr, bytes_per_u_row, v_plane_data.ptr, bytes_per_v_row));
    }
    pub fn update_NV_texture_rect(self: *Texture, rect: Rect, y_plane_data: []const u8, bytes_per_y_row: c_int, uv_plane_data: []const u8, bytes_per_uv_row: c_int) Error!void {
        return ok_or_fail_err(C.SDL_UpdateNVTexture(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), y_plane_data.ptr, bytes_per_y_row, uv_plane_data.ptr, bytes_per_uv_row));
    }
    pub fn lock_for_byte_write(self: *Texture) Error!TextureWriteBytes {
        // VERIFY: SDL_LockTexture writes a ?*anyopaque out-parameter, not a
        // [*]u8; convert after the call.
        var bytes_ptr: ?*anyopaque = null;
        var bytes_per_row: c_int = 0;
        try ok_or_fail_err(C.SDL_LockTexture(self.to_c_ptr(), null, &bytes_ptr, &bytes_per_row));
        // VERIFY: Texture stores its dimensions in `size`; `height` does
        // not exist.
        const total_len: usize = @intCast(self.size.y * bytes_per_row);
        const ptr: [*]u8 = @ptrCast(bytes_ptr.?);
        return TextureWriteBytes{
            .bytes = ptr[0..total_len],
            .bytes_per_row = bytes_per_row,
            .texture = self,
        };
    }
    pub fn lock_rect_for_byte_write(self: *Texture, rect: Rect) Error!TextureWriteBytes {
        var bytes_ptr: ?*anyopaque = null;
        var bytes_per_row: c_int = 0;
        try ok_or_fail_err(C.SDL_LockTexture(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), &bytes_ptr, &bytes_per_row));
        // VERIFY: rect.y is the origin, not the height; the locked row span is
        // rect.size.y rows.
        const total_len: usize = @intCast(rect.size.y * bytes_per_row);
        const ptr: [*]u8 = @ptrCast(bytes_ptr.?);
        return TextureWriteBytes{
            .bytes = ptr[0..total_len],
            .bytes_per_row = bytes_per_row,
            .texture = self,
        };
    }
    pub fn lock_for_surface_write(self: *Texture) Error!TextureWriteSurface {
        var surface: *Surface = undefined;
        try ok_or_fail_err(C.SDL_LockTextureToSurface(self.to_c_ptr(), null, @ptrCast(@alignCast(&surface))));
        return TextureWriteSurface{
            .surface = surface,
            .texture = self,
        };
    }
    pub fn lock_rect_for_surface_write(self: *Texture, rect: Rect) Error!TextureWriteSurface {
        var surface: *Surface = undefined;
        try ok_or_fail_err(C.SDL_LockTextureToSurface(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), @ptrCast(@alignCast(&surface))));
        return TextureWriteSurface{
            .surface = surface,
            .texture = self,
        };
    }

    pub const CreateProps = struct {
        pub const COLORSPACE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_COLORSPACE_NUMBER);
        pub const FORMAT = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_FORMAT_NUMBER);
        pub const ACCESS = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_ACCESS_NUMBER);
        pub const WIDTH = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_WIDTH_NUMBER);
        pub const HEIGHT = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_HEIGHT_NUMBER);
        pub const SDR_WHITE_POINT = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_CREATE_SDR_WHITE_POINT_FLOAT);
        pub const HDR_HEADROOM = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_CREATE_HDR_HEADROOM_FLOAT);
        pub const D3D11_TEXTURE = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D11_TEXTURE_POINTER);
        pub const D3D11_TEXTURE_U = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D11_TEXTURE_U_POINTER);
        pub const D3D11_TEXTURE_V = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D11_TEXTURE_V_POINTER);
        pub const D3D12_TEXTURE = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D12_TEXTURE_POINTER);
        pub const D3D12_TEXTURE_U = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D12_TEXTURE_U_POINTER);
        pub const D3D12_TEXTURE_V = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_D3D12_TEXTURE_V_POINTER);
        pub const METAL_PIXELBUFFER = Property.new(.POINTER, C.SDL_PROP_TEXTURE_CREATE_METAL_PIXELBUFFER_POINTER);
        pub const OPENGL_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGL_TEXTURE_NUMBER);
        pub const OPENGL_TEXTURE_UV = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGL_TEXTURE_UV_NUMBER);
        pub const OPENGL_TEXTURE_U = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGL_TEXTURE_U_NUMBER);
        pub const OPENGL_TEXTURE_V = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGL_TEXTURE_V_NUMBER);
        pub const OPENGLES2_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGLES2_TEXTURE_NUMBER);
        pub const OPENGLES2_TEXTURE_UV = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGLES2_TEXTURE_UV_NUMBER);
        pub const OPENGLES2_TEXTURE_U = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGLES2_TEXTURE_U_NUMBER);
        pub const OPENGLES2_TEXTURE_V = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_OPENGLES2_TEXTURE_V_NUMBER);
        pub const VULKAN_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_CREATE_VULKAN_TEXTURE_NUMBER);
    };
    pub const Props = struct {
        pub const COLORSPACE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_COLORSPACE_NUMBER);
        pub const FORMAT = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_FORMAT_NUMBER);
        pub const ACCESS = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_ACCESS_NUMBER);
        pub const WIDTH = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_WIDTH_NUMBER);
        pub const HEIGHT = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_HEIGHT_NUMBER);
        pub const SDR_WHITE_POINT = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_SDR_WHITE_POINT_FLOAT);
        pub const HDR_HEADROOM = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_HDR_HEADROOM_FLOAT);
        pub const D3D11_TEXTURE = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D11_TEXTURE_POINTER);
        pub const D3D11_TEXTURE_U = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D11_TEXTURE_U_POINTER);
        pub const D3D11_TEXTURE_V = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D11_TEXTURE_V_POINTER);
        pub const D3D12_TEXTURE = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D12_TEXTURE_POINTER);
        pub const D3D12_TEXTURE_U = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D12_TEXTURE_U_POINTER);
        pub const D3D12_TEXTURE_V = Property.new(.POINTER, C.SDL_PROP_TEXTURE_D3D12_TEXTURE_V_POINTER);
        pub const OPENGL_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGL_TEXTURE_NUMBER);
        pub const OPENGL_TEXTURE_UV = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGL_TEXTURE_UV_NUMBER);
        pub const OPENGL_TEXTURE_U = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGL_TEXTURE_U_NUMBER);
        pub const OPENGL_TEXTURE_V = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGL_TEXTURE_V_NUMBER);
        pub const OPENGL_TEXTURE_TARGET = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_OPENGL_TEX_W_FLOAT);
        pub const OPENGL_TEXTURE_WIDTH = Property.new(.FLOAT, C.SDL_PROP_TEXTURE_OPENGL_TEX_H_FLOAT);
        pub const OPENGLES2_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGLES2_TEXTURE_NUMBER);
        pub const OPENGLES2_TEXTURE_UV = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGLES2_TEXTURE_UV_NUMBER);
        pub const OPENGLES2_TEXTURE_U = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGLES2_TEXTURE_U_NUMBER);
        pub const OPENGLES2_TEXTURE_V = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGLES2_TEXTURE_V_NUMBER);
        pub const OPENGLES2_TEXTURE_TARGET = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_OPENGLES2_TEXTURE_TARGET_NUMBER);
        pub const VULKAN_TEXTURE = Property.new(.INTEGER, C.SDL_PROP_TEXTURE_VULKAN_TEXTURE_NUMBER);
    };

    pub fn set_palette(texture: *Texture, palette: *ColorPalette) Error!void {
        return ok_or_fail_err(C.SDL_SetTexturePalette(texture.to_c_ptr(), palette.to_c_ptr()));
    }
    pub fn get_palette(texture: *Texture) ?*ColorPalette {
        return @ptrCast(C.SDL_GetTexturePalette(texture.to_c_ptr()));
    }
};

pub const BlendFactor = enum(C.SDL_BlendFactor) {
    ZERO = C.SDL_BLENDFACTOR_ZERO,
    ONE = C.SDL_BLENDFACTOR_ONE,
    SRC_COLOR = C.SDL_BLENDFACTOR_SRC_COLOR,
    ONE_MINUS_SRC_COLOR = C.SDL_BLENDFACTOR_ONE_MINUS_SRC_COLOR,
    SRC_ALPHA = C.SDL_BLENDFACTOR_SRC_ALPHA,
    ONE_MINUS_SRC_ALPHA = C.SDL_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
    DST_COLOR = C.SDL_BLENDFACTOR_DST_COLOR,
    ONE_MINUS_DST_COLOR = C.SDL_BLENDFACTOR_ONE_MINUS_DST_COLOR,
    DST_ALPHA = C.SDL_BLENDFACTOR_DST_ALPHA,
    ONE_MINUS_DST_ALPHA = C.SDL_BLENDFACTOR_ONE_MINUS_DST_ALPHA,

    pub const to_c = c_enum_conversions(BlendFactor, C.SDL_BlendFactor).to_c;
    pub const from_c = c_enum_conversions(BlendFactor, C.SDL_BlendFactor).from_c;
};

pub const PixelType = enum(C.SDL_PixelType) {
    UNKNOWN = C.SDL_PIXELTYPE_UNKNOWN,
    INDEX_1 = C.SDL_PIXELTYPE_INDEX1,
    INDEX_2 = C.SDL_PIXELTYPE_INDEX2,
    INDEX_4 = C.SDL_PIXELTYPE_INDEX4,
    INDEX_8 = C.SDL_PIXELTYPE_INDEX8,
    PACKED_8 = C.SDL_PIXELTYPE_PACKED8,
    PACKED_16 = C.SDL_PIXELTYPE_PACKED16,
    PACKED_32 = C.SDL_PIXELTYPE_PACKED32,
    ARRAY_U8 = C.SDL_PIXELTYPE_ARRAYU8,
    ARRAY_U16 = C.SDL_PIXELTYPE_ARRAYU16,
    ARRAY_U32 = C.SDL_PIXELTYPE_ARRAYU32,
    ARRAY_F16 = C.SDL_PIXELTYPE_ARRAYF16,
    ARRAY_F32 = C.SDL_PIXELTYPE_ARRAYF32,

    pub const to_c = c_enum_conversions(PixelType, C.SDL_PixelType).to_c;
    pub const from_c = c_enum_conversions(PixelType, C.SDL_PixelType).from_c;
};

pub const BitmapOrder = enum(C.SDL_BitmapOrder) {
    NONE = C.SDL_BITMAPORDER_NONE,
    _4321 = C.SDL_BITMAPORDER_4321,
    _1234 = C.SDL_BITMAPORDER_1234,

    pub const to_c = c_enum_conversions(BitmapOrder, C.SDL_BitmapOrder).to_c;
    pub const from_c = c_enum_conversions(BitmapOrder, C.SDL_BitmapOrder).from_c;
};

pub const PackedOrder = enum(C.SDL_PackedOrder) {
    NONE = C.SDL_PACKEDORDER_NONE,
    XRGB = C.SDL_PACKEDORDER_XRGB,
    RGBX = C.SDL_PACKEDORDER_RGBX,
    ARGB = C.SDL_PACKEDORDER_ARGB,
    RGBA = C.SDL_PACKEDORDER_RGBA,
    XBGR = C.SDL_PACKEDORDER_XBGR,
    BGRX = C.SDL_PACKEDORDER_BGRX,
    ABGR = C.SDL_PACKEDORDER_ABGR,
    BGRA = C.SDL_PACKEDORDER_BGRA,

    pub const to_c = c_enum_conversions(PackedOrder, C.SDL_PackedOrder).to_c;
    pub const from_c = c_enum_conversions(PackedOrder, C.SDL_PackedOrder).from_c;
};

pub const ArrayOrder = enum(C.SDL_ArrayOrder) {
    NONE = C.SDL_ARRAYORDER_NONE,
    RGB = C.SDL_ARRAYORDER_RGB,
    RGBA = C.SDL_ARRAYORDER_RGBA,
    ARGB = C.SDL_ARRAYORDER_ARGB,
    BGR = C.SDL_ARRAYORDER_BGR,
    BGRA = C.SDL_ARRAYORDER_BGRA,
    ABGR = C.SDL_ARRAYORDER_ABGR,

    pub const to_c = c_enum_conversions(ArrayOrder, C.SDL_ArrayOrder).to_c;
    pub const from_c = c_enum_conversions(ArrayOrder, C.SDL_ArrayOrder).from_c;
};

pub const PackedLayout = enum(C.SDL_PackedLayout) {
    NONE = C.SDL_PACKEDLAYOUT_NONE,
    _332 = C.SDL_PACKEDLAYOUT_332,
    _4444 = C.SDL_PACKEDLAYOUT_4444,
    _1555 = C.SDL_PACKEDLAYOUT_1555,
    _5551 = C.SDL_PACKEDLAYOUT_5551,
    _565 = C.SDL_PACKEDLAYOUT_565,
    _8888 = C.SDL_PACKEDLAYOUT_8888,
    _2101010 = C.SDL_PACKEDLAYOUT_2101010,
    _1010102 = C.SDL_PACKEDLAYOUT_1010102,

    pub const to_c = c_enum_conversions(PackedLayout, C.SDL_PackedLayout).to_c;
    pub const from_c = c_enum_conversions(PackedLayout, C.SDL_PackedLayout).from_c;
};

pub const ColorType = enum(C.SDL_ColorType) {
    UNKNOWN = C.SDL_COLOR_TYPE_UNKNOWN,
    RGB = C.SDL_COLOR_TYPE_RGB,
    YCBCR = C.SDL_COLOR_TYPE_YCBCR,

    pub const to_c = c_enum_conversions(ColorType, C.SDL_ColorType).to_c;
    pub const from_c = c_enum_conversions(ColorType, C.SDL_ColorType).from_c;
};

pub const ColorRange = enum(C.SDL_ColorRange) {
    UNKNOWN = C.SDL_COLOR_RANGE_UNKNOWN,
    LIMITED = C.SDL_COLOR_RANGE_LIMITED,
    FULL = C.SDL_COLOR_RANGE_FULL,

    pub const to_c = c_enum_conversions(ColorRange, C.SDL_ColorRange).to_c;
    pub const from_c = c_enum_conversions(ColorRange, C.SDL_ColorRange).from_c;
};

pub const Version = extern struct {
    major: u8 = 0,
    minor: u8 = 0,
    patch: u8 = 0,

    /// SDL packs the runtime version into the same integer used by the
    /// `SDL_VERSIONNUM` C macro.
    pub fn from_packed(packed_version: c_int) Version {
        const value: u32 = @intCast(packed_version);
        return .{
            .major = @intCast((value / 1_000_000) % 100),
            .minor = @intCast((value / 1_000) % 1_000),
            .patch = @intCast(value % 1_000),
        };
    }

    pub fn to_packed(self: Version) c_int {
        return @intCast(@as(u32, self.major) * 1_000_000 + @as(u32, self.minor) * 1_000 + self.patch);
    }

    pub fn at_least(self: Version, other: Version) bool {
        return self.to_packed() >= other.to_packed();
    }
};

pub const CpuFeatures = struct {
    altivec: bool,
    mmx: bool,
    sse: bool,
    sse2: bool,
    sse3: bool,
    sse41: bool,
    sse42: bool,
    avx: bool,
    avx2: bool,
    avx512f: bool,
    arm_simd: bool,
    neon: bool,
    lsx: bool,
    lasx: bool,
};

pub const System = struct {
    pub fn is_screen_saver_enabled() bool {
        return C.SDL_ScreenSaverEnabled();
    }
    pub fn enable_screen_saver() Error!void {
        return ok_or_fail_err(C.SDL_EnableScreenSaver());
    }
    pub fn disable_screen_saver() Error!void {
        return ok_or_fail_err(C.SDL_DisableScreenSaver());
    }
    pub fn get_theme() SystemTheme {
        return SystemTheme.from_c(C.SDL_GetSystemTheme());
    }
    pub fn get_num_logical_cpu_cores() c_int {
        return C.SDL_GetNumLogicalCPUCores();
    }
    pub fn get_cpu_cache_line_size() c_int {
        return C.SDL_GetCPUCacheLineSize();
    }
    pub fn get_system_ram_megabytes() c_int {
        return C.SDL_GetSystemRAM();
    }
    pub fn get_simd_alignment() usize {
        return C.SDL_GetSIMDAlignment();
    }
    pub fn get_cpu_features() CpuFeatures {
        return .{
            .altivec = C.SDL_HasAltiVec(),
            .mmx = C.SDL_HasMMX(),
            .sse = C.SDL_HasSSE(),
            .sse2 = C.SDL_HasSSE2(),
            .sse3 = C.SDL_HasSSE3(),
            .sse41 = C.SDL_HasSSE41(),
            .sse42 = C.SDL_HasSSE42(),
            .avx = C.SDL_HasAVX(),
            .avx2 = C.SDL_HasAVX2(),
            .avx512f = C.SDL_HasAVX512F(),
            .arm_simd = C.SDL_HasARMSIMD(),
            .neon = C.SDL_HasNEON(),
            .lsx = C.SDL_HasLSX(),
            .lasx = C.SDL_HasLASX(),
        };
    }

    /// Returns the version of the loaded SDL runtime.
    pub fn get_version() Version {
        return Version.from_packed(C.SDL_GetVersion());
    }
    /// Returns the source revision used to build the loaded SDL runtime.
    pub fn get_revision() ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetRevision());
    }
    /// Returns the platform name, such as `"linux"` or `"windows"`.
    pub fn get_platform() ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetPlatform());
    }
    pub fn open_url(url: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_OpenURL(url.ptr));
    }
    pub fn is_tablet() bool {
        return C.SDL_IsTablet();
    }
    pub fn is_tv() bool {
        return C.SDL_IsTV();
    }

    pub fn on_application_will_terminate() void {
        C.SDL_OnApplicationWillTerminate();
    }
    pub fn on_application_did_receive_memory_warning() void {
        C.SDL_OnApplicationDidReceiveMemoryWarning();
    }
    pub fn on_application_will_enter_background() void {
        C.SDL_OnApplicationWillEnterBackground();
    }
    pub fn on_application_did_enter_background() void {
        C.SDL_OnApplicationDidEnterBackground();
    }
    pub fn on_application_will_enter_foreground() void {
        C.SDL_OnApplicationWillEnterForeground();
    }
    pub fn on_application_did_enter_foreground() void {
        C.SDL_OnApplicationDidEnterForeground();
    }

    pub fn get_page_size() c_int {
        return C.SDL_GetSystemPageSize();
    }
};

pub const Clipboard = struct {
    pub fn get_text() Error!OwnedString {
        return OwnedString{ .str = try nonempty_str_or_null_err(C.SDL_GetClipboardText()) };
    }
    pub fn set_text(text: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetClipboardText(text));
    }
    pub fn has_text() bool {
        return C.SDL_HasClipboardText();
    }
    pub fn get_primary_selection_text() Error!OwnedString {
        return OwnedString{ .str = try nonempty_str_or_null_err(C.SDL_GetPrimarySelectionText()) };
    }
    pub fn set_primary_selection_text(text: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetPrimarySelectionText(text.ptr));
    }
    pub fn has_primary_selection_text() bool {
        return C.SDL_HasPrimarySelectionText();
    }

    pub fn set_data(
        callback: ?*const ClipboardDataCallback,
        cleanup: ?*const ClipboardCleanupCallback,
        userdata: ?*anyopaque,
        mime_types: []const [*:0]const u8,
    ) Error!void {
        return ok_or_fail_err(C.SDL_SetClipboardData(@ptrCast(callback), @ptrCast(cleanup), userdata, @ptrCast(mime_types.ptr), mime_types.len));
    }
    pub fn clear_data() Error!void {
        return ok_or_fail_err(C.SDL_ClearClipboardData());
    }
    pub fn get_data(mime_type: [:0]const u8) Error!OwnedBytes {
        var len: usize = 0;
        const ptr = C.SDL_GetClipboardData(mime_type.ptr, &len);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = len };
    }
    pub fn has_data(mime_type: [:0]const u8) bool {
        return C.SDL_HasClipboardData(mime_type.ptr);
    }
    pub fn get_mime_types() Error!MimeTypeList {
        var count: usize = 0;
        const list = C.SDL_GetClipboardMimeTypes(&count);
        if (list == null) return Error.SDL_null_value;
        return .{ .list = @ptrCast(list), .len = count };
    }
};

pub const ClipboardDataCallback = fn (userdata: ?*anyopaque, mime_type: [*:0]const u8, size: *usize) callconv(.c) ?*const anyopaque;
pub const ClipboardCleanupCallback = fn (userdata: ?*anyopaque) callconv(.c) void;

pub const MimeTypeList = struct {
    list: [*]?[*:0]const u8,
    len: usize,

    pub fn slice(self: MimeTypeList) []const ?[*:0]const u8 {
        return self.list[0..self.len];
    }
    pub fn free(self: MimeTypeList) void {
        Mem.free(@ptrCast(self.list));
    }
};

pub const OwnedBytes = extern struct {
    ptr: ?[*]u8 = null,
    len: usize = 0,

    pub fn slice(self: OwnedBytes) []u8 {
        return if (self.ptr) |p| p[0..self.len] else &[_]u8{};
    }
    pub fn free(self: OwnedBytes) void {
        Mem.free(self.ptr);
    }
};

/// An SDL-owned array whose lifetime must end with an explicit `free`.
/// SDL returns several device lists in this shape; keeping the count next to
/// the pointer makes the wrapper safe to use with non-pointer element types.
pub fn OwnedArray(comptime T: type) type {
    return struct {
        ptr: [*]T,
        len: usize,

        pub fn slice(self: @This()) []T {
            return self.ptr[0..self.len];
        }
        pub fn free(self: @This()) void {
            Mem.free(@ptrCast(self.ptr));
        }
    };
}

pub const OwnedString = extern struct {
    str: [*:0]u8,

    pub fn slice(self: OwnedString) [:0]u8 {
        return Types.make_slice_from_sentinel_ptr(u8, 0, self.str);
    }

    pub fn free(self: OwnedString) void {
        return Mem.free(self.str);
    }
};

// VERIFY(rule 8.1): SDL_DisplayOrientation uses an unsigned C enum.
pub const DisplayOrientation = enum(c_uint) {
    UNKNOWN = C.SDL_ORIENTATION_UNKNOWN,
    LANDSCAPE = C.SDL_ORIENTATION_LANDSCAPE,
    LANDSCAPE_FLIPPED = C.SDL_ORIENTATION_LANDSCAPE_FLIPPED,
    PORTRAIT = C.SDL_ORIENTATION_PORTRAIT,
    PORTRAIT_FLIPPED = C.SDL_ORIENTATION_PORTRAIT_FLIPPED,

    inline fn to_c(self: DisplayOrientation) c_uint {
        return @backingInt(self);
    }
    inline fn from_c(val: c_uint) DisplayOrientation {
        return @fromBackingInt(@intCast(val));
    }
};

pub const DisplayID = extern struct {
    id: u32 = 0,

    pub fn get_all_displays() Error!DisplayList {
        var len: c_int = 0;
        return DisplayList{ .ids = (try ptr_cast_or_null_err([*]DisplayID, C.SDL_GetDisplays(&len)))[0..@intCast(len)] };
    }
    pub fn get_primary_display() Error!DisplayID {
        return DisplayID{ .id = try nonzero_or_null_err(C.SDL_GetPrimaryDisplay()) };
    }
    pub fn get_properties(self: DisplayID) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetDisplayProperties(self.id)) };
    }
    pub fn get_name(self: DisplayID) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetDisplayName(self.id));
    }
    pub fn get_bounds(self: DisplayID) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetDisplayBounds(self.id, @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn get_usable_bounds(self: DisplayID) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetDisplayUsableBounds(self.id, @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn get_natural_orientation(self: DisplayID) DisplayOrientation {
        return DisplayOrientation.from_c(C.SDL_GetNaturalDisplayOrientation(self.id));
    }
    pub fn get_current_orientation(self: DisplayID) DisplayOrientation {
        return DisplayOrientation.from_c(C.SDL_GetCurrentDisplayOrientation(self.id));
    }
    pub fn get_content_scale(self: DisplayID) f32 {
        return C.SDL_GetDisplayContentScale(self.id);
    }
    pub fn get_all_fullscreen_modes(self: DisplayID) Error!DisplayModeList {
        // VERIFY: len is an out-parameter and must be mutable.
        var len: c_int = 0;
        return DisplayModeList{
            .modes = (try ptr_cast_or_null_err([*]*DisplayMode, C.SDL_GetFullscreenDisplayModes(self.id, &len)))[0..@intCast(len)],
        };
    }
    pub fn get_closest_fullscreen_mode(self: DisplayID, options: ClosestDisplayModeOptions) Error!DisplayMode {
        // VERIFY: mode is an out-parameter and must be mutable.
        var mode = DisplayMode{};
        try ok_or_null_err(C.SDL_GetClosestFullscreenDisplayMode(self.id, options.width, options.height, options.refresh_rate, options.include_high_density_modes, @ptrCast(@alignCast(&mode))));
        return mode;
    }
    pub fn get_desktop_mode(self: DisplayID) Error!*const DisplayMode {
        return ptr_cast_or_null_err(*const DisplayMode, C.SDL_GetDesktopDisplayMode(self.id));
    }
    pub fn get_current_mode(self: DisplayID) Error!*const DisplayMode {
        return ptr_cast_or_null_err(*const DisplayMode, C.SDL_GetCurrentDisplayMode(self.id));
    }
    pub fn get_display_for_point(point: Vec2i) Error!DisplayID {
        return DisplayID{ .id = try nonzero_or_null_err(C.SDL_GetDisplayForPoint(@ptrCast(@alignCast(&point)))) };
    }
    pub fn get_display_for_rect(rect: Rect) Error!DisplayID {
        return DisplayID{ .id = try nonzero_or_null_err(C.SDL_GetDisplayForRect(@ptrCast(@alignCast(&rect)))) };
    }

    pub const Props = struct {
        pub const HDR_ENABLED = Property.new(.BOOLEAN, C.SDL_PROP_DISPLAY_HDR_ENABLED_BOOLEAN);
        pub const KMSDRM_PANEL_ORIENTATION = Property.new(.INTEGER, C.SDL_PROP_DISPLAY_KMSDRM_PANEL_ORIENTATION_NUMBER);
    };
};

pub const ClosestDisplayModeOptions = struct {
    // VERIFY(rule 8.1): SDL_GetClosestFullscreenDisplayMode takes c_int width
    // and height, not floats.
    width: c_int = 800,
    height: c_int = 600,
    refresh_rate: f32 = 60.0,
    include_high_density_modes: bool = true,
};

pub const WindowID = extern struct {
    id: u32 = 0,

    pub fn get_window(self: WindowID) Error!*Window {
        return try ptr_cast_or_null_err(*Window, C.SDL_GetWindowFromID(self.id));
    }
};

// VERIFY(rule 5): SDL_DisplayModeData is opaque in C; the previous extern
// struct wrapper made DisplayMode's `data` field a value instead of a pointer.
pub const DisplayModeData = opaque {};

pub const PixelFormat = enum(c_int) { //C.SDL_PixelFormat is c_uint, but vals are c_int. Weird binding gen issue, should be functionally the same
    UNKNOWN = C.SDL_PIXELFORMAT_UNKNOWN,
    INDEX_1_LSB = C.SDL_PIXELFORMAT_INDEX1LSB,
    INDEX_1_MSB = C.SDL_PIXELFORMAT_INDEX1MSB,
    INDEX_2_LSB = C.SDL_PIXELFORMAT_INDEX2LSB,
    INDEX_2_MSB = C.SDL_PIXELFORMAT_INDEX2MSB,
    INDEX_4_LSB = C.SDL_PIXELFORMAT_INDEX4LSB,
    INDEX_4_MSB = C.SDL_PIXELFORMAT_INDEX4MSB,
    INDEX_8 = C.SDL_PIXELFORMAT_INDEX8,
    RGB_332 = C.SDL_PIXELFORMAT_RGB332,
    XRGB_4444 = C.SDL_PIXELFORMAT_XRGB4444,
    XBGR_4444 = C.SDL_PIXELFORMAT_XBGR4444,
    XRGB_1555 = C.SDL_PIXELFORMAT_XRGB1555,
    XBGR_1555 = C.SDL_PIXELFORMAT_XBGR1555,
    ARGB_4444 = C.SDL_PIXELFORMAT_ARGB4444,
    RGBA_4444 = C.SDL_PIXELFORMAT_RGBA4444,
    ABGR_4444 = C.SDL_PIXELFORMAT_ABGR4444,
    BGRA_4444 = C.SDL_PIXELFORMAT_BGRA4444,
    ARGB_1555 = C.SDL_PIXELFORMAT_ARGB1555,
    RGBA_5551 = C.SDL_PIXELFORMAT_RGBA5551,
    ABGR_1555 = C.SDL_PIXELFORMAT_ABGR1555,
    BGRA_5551 = C.SDL_PIXELFORMAT_BGRA5551,
    RGB_565 = C.SDL_PIXELFORMAT_RGB565,
    BGR_565 = C.SDL_PIXELFORMAT_BGR565,
    RGB_24 = C.SDL_PIXELFORMAT_RGB24,
    BGR_24 = C.SDL_PIXELFORMAT_BGR24,
    XRGB_8888 = C.SDL_PIXELFORMAT_XRGB8888,
    RGBX_8888 = C.SDL_PIXELFORMAT_RGBX8888,
    XBGR_8888 = C.SDL_PIXELFORMAT_XBGR8888,
    BGRX_8888 = C.SDL_PIXELFORMAT_BGRX8888,
    ARGB_8888 = C.SDL_PIXELFORMAT_ARGB8888,
    RGBA_8888 = C.SDL_PIXELFORMAT_RGBA8888,
    ABGR_8888 = C.SDL_PIXELFORMAT_ABGR8888,
    BGRA_8888 = C.SDL_PIXELFORMAT_BGRA8888,
    XRGB_2101010 = C.SDL_PIXELFORMAT_XRGB2101010,
    XBGR_2101010 = C.SDL_PIXELFORMAT_XBGR2101010,
    ARGB_2101010 = C.SDL_PIXELFORMAT_ARGB2101010,
    ABGR_2101010 = C.SDL_PIXELFORMAT_ABGR2101010,
    RGB_48 = C.SDL_PIXELFORMAT_RGB48,
    BGR_48 = C.SDL_PIXELFORMAT_BGR48,
    RGBA_64 = C.SDL_PIXELFORMAT_RGBA64,
    ARGB_64 = C.SDL_PIXELFORMAT_ARGB64,
    BGRA_64 = C.SDL_PIXELFORMAT_BGRA64,
    ABGR_64 = C.SDL_PIXELFORMAT_ABGR64,
    RGB_48_FLOAT = C.SDL_PIXELFORMAT_RGB48_FLOAT,
    BGR_48_FLOAT = C.SDL_PIXELFORMAT_BGR48_FLOAT,
    RGBA_64_FLOAT = C.SDL_PIXELFORMAT_RGBA64_FLOAT,
    ARGB_64_FLOAT = C.SDL_PIXELFORMAT_ARGB64_FLOAT,
    BGRA_64_FLOAT = C.SDL_PIXELFORMAT_BGRA64_FLOAT,
    ABGR_64_FLOAT = C.SDL_PIXELFORMAT_ABGR64_FLOAT,
    RGB_96_FLOAT = C.SDL_PIXELFORMAT_RGB96_FLOAT,
    BGR_96_FLOAT = C.SDL_PIXELFORMAT_BGR96_FLOAT,
    RGBA_128_FLOAT = C.SDL_PIXELFORMAT_RGBA128_FLOAT,
    ARGB_128_FLOAT = C.SDL_PIXELFORMAT_ARGB128_FLOAT,
    BGRA_128_FLOAT = C.SDL_PIXELFORMAT_BGRA128_FLOAT,
    ABGR_128_FLOAT = C.SDL_PIXELFORMAT_ABGR128_FLOAT,
    YV12 = C.SDL_PIXELFORMAT_YV12,
    IYUV = C.SDL_PIXELFORMAT_IYUV,
    YUY2 = C.SDL_PIXELFORMAT_YUY2,
    UYVY = C.SDL_PIXELFORMAT_UYVY,
    YVYU = C.SDL_PIXELFORMAT_YVYU,
    NV12 = C.SDL_PIXELFORMAT_NV12,
    NV21 = C.SDL_PIXELFORMAT_NV21,
    P010 = C.SDL_PIXELFORMAT_P010,
    EXTERNAL_OES = C.SDL_PIXELFORMAT_EXTERNAL_OES,
    MJPG = C.SDL_PIXELFORMAT_MJPG,
    _,

    pub const RGBA_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_RGBA32);
    pub const ARGB_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_ARGB32);
    pub const BGRA_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_BGRA32);
    pub const ABGR_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_ABGR32);
    pub const RGBX_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_RGBX32);
    pub const XRGB_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_XRGB32);
    pub const BGRX_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_BGRX32);
    pub const XBGR_32 = PixelFormat.from_c(C.SDL_PIXELFORMAT_XBGR32);

    pub fn custom_four_cc(str: []const u8) PixelFormat {
        assert_with_reason(str.len == 4, @src(), "invalid four_cc code `{s}`: four_cc format codes must have exactly 4 chars (use space ` ` to fill spots if needed)", .{str});
        return PixelFormat.from_c(@intCast(C.SDL_DEFINE_PIXELFOURCC(str[0], str[1], str[2], str[3])));
    }

    pub fn custom(pixel_type: PixelType, order: PixelOrder, layout: PackedLayout, bits: c_uint, bytes: c_uint) PixelFormat {
        return PixelFormat.from_c(@intCast(C.SDL_DEFINE_PIXELFORMAT(
            @as(c_int, @intCast(pixel_type.to_c())),
            @as(c_int, @intCast(order.to_c())),
            @as(c_int, @intCast(layout.to_c())),
            @as(c_int, @intCast(bits)),
            @as(c_int, @intCast(bytes)),
        )));
    }

    // VERIFY(rule 17): the translated SDL_PIXEL* / SDL_ISPIXELFORMAT_* macros
    // compare a bool result against 0 and do not accept runtime wrapper enums.
    // Implement the same bit tests explicitly against the C integers instead.
    pub fn get_flags(self: PixelFormat) c_uint {
        return @intCast((self.to_c() >> 28) & 0x0F);
    }
    pub fn get_pixel_type(self: PixelFormat) PixelType {
        // VERIFY: this extracted the flag bit via SDL_PIXELFLAG instead of the
        // type field via SDL_PIXELTYPE.
        return PixelType.from_c(@intCast((self.to_c() >> 24) & 0x0F));
    }
    pub fn get_pixel_order(self: PixelFormat) PixelOrder {
        return PixelOrder.from_raw(@intCast((self.to_c() >> 20) & 0x0F));
    }
    pub fn get_pixel_layout(self: PixelFormat) PackedLayout {
        return PackedLayout.from_c(@intCast((self.to_c() >> 16) & 0x0F));
    }

    pub fn bits_per_pixel(self: PixelFormat) c_int {
        if (self.is_four_cc()) return 0;
        return @intCast((self.to_c() >> 8) & 0xFF);
    }

    pub fn bytes_per_pixel(self: PixelFormat) c_int {
        if (self.is_four_cc()) {
            const format = self.to_c();
            if (format == C.SDL_PIXELFORMAT_YUY2 or format == C.SDL_PIXELFORMAT_UYVY or format == C.SDL_PIXELFORMAT_YVYU or format == C.SDL_PIXELFORMAT_P010) return 2;
            return 1;
        }
        return @intCast(self.to_c() & 0xFF);
    }

    pub fn bits_per_pixel_uint(self: PixelFormat) c_uint {
        return @intCast(self.bits_per_pixel());
    }

    pub fn bytes_per_pixel_uint(self: PixelFormat) c_uint {
        return @intCast(self.bytes_per_pixel());
    }

    pub fn is_indexed(self: PixelFormat) bool {
        if (self.is_four_cc()) return false;
        return switch (self.get_pixel_type()) {
            .INDEX_1, .INDEX_2, .INDEX_4, .INDEX_8 => true,
            else => false,
        };
    }

    pub fn is_packed(self: PixelFormat) bool {
        if (self.is_four_cc()) return false;
        return switch (self.get_pixel_type()) {
            .PACKED_8, .PACKED_16, .PACKED_32 => true,
            else => false,
        };
    }

    pub fn is_array(self: PixelFormat) bool {
        if (self.is_four_cc()) return false;
        return switch (self.get_pixel_type()) {
            .ARRAY_U8, .ARRAY_U16, .ARRAY_U32, .ARRAY_F16, .ARRAY_F32 => true,
            else => false,
        };
    }

    pub fn is_10_bit(self: PixelFormat) bool {
        if (self.is_four_cc()) return false;
        return self.get_pixel_type() == .PACKED_32 and self.get_pixel_layout() == ._2101010;
    }

    pub fn is_float(self: PixelFormat) bool {
        if (self.is_four_cc()) return false;
        return self.get_pixel_type() == .ARRAY_F16 or self.get_pixel_type() == .ARRAY_F32;
    }

    pub fn is_integer(self: PixelFormat) bool {
        return !self.is_float();
    }

    pub fn has_alpha(self: PixelFormat) bool {
        const order = self.get_pixel_order();
        if (self.is_packed()) {
            return switch (order.packed_order) {
                .ARGB, .RGBA, .ABGR, .BGRA => true,
                else => false,
            };
        }
        if (self.is_array()) {
            return switch (order.array_order) {
                .ARGB, .RGBA, .ABGR, .BGRA => true,
                else => false,
            };
        }
        return false;
    }

    pub fn is_four_cc(self: PixelFormat) bool {
        const format = self.to_c();
        return format != 0 and self.get_flags() != 1;
    }

    pub const PixelOrder = extern union {
        bitmap_order: BitmapOrder,
        packed_order: PackedOrder,
        array_order: ArrayOrder,

        // VERIFY(rule 17): explicit raw access replaces @bitCast to/from the
        // wrapper union.
        pub fn from_raw(raw: c_uint) PixelOrder {
            return @as(*const PixelOrder, @ptrCast(&raw)).*;
        }
        pub fn to_c(self: PixelOrder) c_uint {
            return @as(*const c_uint, @ptrCast(@alignCast(&self))).*;
        }

        pub fn new_bitmap_order(order: BitmapOrder) PixelOrder {
            return PixelOrder{ .bitmap_order = order };
        }
        pub fn new_packed_order(order: PackedOrder) PixelOrder {
            return PixelOrder{ .packed_order = order };
        }
        pub fn new_array_order(order: ArrayOrder) PixelOrder {
            return PixelOrder{ .array_order = order };
        }
    };

    pub const to_c = c_enum_conversions_compat(PixelFormat, c_int, C.SDL_PixelFormat).to_c;
    pub const from_c = c_enum_conversions_compat(PixelFormat, c_int, C.SDL_PixelFormat).from_c;
    pub const to_c_inter = c_enum_conversions_compat(PixelFormat, c_int, C.SDL_PixelFormat).to_c_inter;
    pub const from_c_inter = c_enum_conversions_compat(PixelFormat, c_int, C.SDL_PixelFormat).from_c_inter;
    pub const Masks = struct {
        bits_per_pixel: c_int,
        red: u32,
        green: u32,
        blue: u32,
        alpha: u32,
    };

    pub fn name(self: PixelFormat) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetPixelFormatName(self.to_c()));
    }
    pub fn get_masks(self: PixelFormat) Error!Masks {
        var bpp: c_int = 0;
        var red: u32 = 0;
        var green: u32 = 0;
        var blue: u32 = 0;
        var alpha: u32 = 0;
        try ok_or_fail_err(C.SDL_GetMasksForPixelFormat(self.to_c(), &bpp, &red, &green, &blue, &alpha));
        return .{ .bits_per_pixel = bpp, .red = red, .green = green, .blue = blue, .alpha = alpha };
    }
    pub fn from_masks(bpp: c_int, red: u32, green: u32, blue: u32, alpha: u32) PixelFormat {
        return PixelFormat.from_c(C.SDL_GetPixelFormatForMasks(bpp, red, green, blue, alpha));
    }
    pub fn details(self: PixelFormat) Error!*const PixelFormatDetails {
        return ptr_cast_or_fail_err(*const PixelFormatDetails, C.SDL_GetPixelFormatDetails(self.to_c()));
    }

    pub fn struct_type(comptime format: PixelFormat) type {
        return switch (comptime format) {
            .ARGB_8888, .XRGB_8888 => if (LITTLE_ENDIAN) PixelStruct.BGRA_U_8888 else PixelStruct.ARGB_U_8888,
            .RGBA_8888, .RGBX_8888 => if (LITTLE_ENDIAN) PixelStruct.ABGR_U_8888 else PixelStruct.RGBA_U_8888,
            .ABGR_8888, .XBGR_8888 => if (LITTLE_ENDIAN) PixelStruct.RGBA_U_8888 else PixelStruct.ABGR_U_8888,
            .BGRA_8888, .BGRX_8888 => if (LITTLE_ENDIAN) PixelStruct.ARGB_U_8888 else PixelStruct.BGRA_U_8888,
            .XRGB_4444 => PixelStruct.Opaque16,
            .XBGR_4444 => PixelStruct.Opaque16,
            .XRGB_1555 => PixelStruct.Opaque16,
            .XBGR_1555 => PixelStruct.Opaque16,
            .ARGB_4444 => PixelStruct.Opaque16,
            .RGBA_4444 => PixelStruct.Opaque16,
            .ABGR_4444 => PixelStruct.Opaque16,
            .BGRA_4444 => PixelStruct.Opaque16,
            .ARGB_1555 => PixelStruct.Opaque16,
            .RGBA_5551 => PixelStruct.Opaque16,
            .ABGR_1555 => PixelStruct.Opaque16,
            .BGRA_5551 => PixelStruct.Opaque16,
            .RGB_565 => PixelStruct.Opaque16,
            .BGR_565 => PixelStruct.Opaque16,
            .INDEX_8 => PixelStruct.Opaque8,
            .RGB_332 => PixelStruct.Opaque8,
            .XRGB_2101010 => PixelStruct.Opaque32,
            .XBGR_2101010 => PixelStruct.Opaque32,
            .ARGB_2101010 => PixelStruct.Opaque32,
            .ABGR_2101010 => PixelStruct.Opaque32,
            .RGB_24 => PixelStruct.Opaque24,
            .BGR_24 => PixelStruct.Opaque24,
            else => assert_unreachable(@src(), "format `{s}` has no defined struct layout", .{@tagName(format)}),
        };
    }

    pub fn to_gpu_texture_format(self: PixelFormat) GpuTextureFormat {
        return GpuTextureFormat.from_c(C.SDL_GetGPUTextureFormatFromPixelFormat(self.to_c()));
    }
};

pub const PixelStruct = struct {
    // SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM
    // SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM_SRGB
    // SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UINT
    // SDL_PIXELFORMAT_RGBA32
    // (On Little-Endian: SDL_PIXELFORMAT_ABGR8888)
    pub const RGBA_U_8888 = Root.Color.Color(u8, .RGBA);
    // SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM
    // SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM_SRGB
    // SDL_PIXELFORMAT_BGRA32
    // (On Little-Endian: SDL_PIXELFORMAT_ARGB8888)
    pub const BGRA_U_8888 = Root.Color.Color(u8, .BGRA);
    // SDL_GPU_TEXTUREFORMAT_R8G8B8A8_SNORM
    // SDL_GPU_TEXTUREFORMAT_R8G8B8A8_INT
    pub const RGBA_I_8888 = Root.Color.Color(i8, .RGBA);
    // SDL_PIXELFORMAT_RGB24
    pub const RGB_U_888 = Root.Color.Color(u8, .RGBA);
    // SDL_PIXELFORMAT_BGR24
    pub const BGR_U_888 = Root.Color.Color(u8, .BGR);
    // SDL_GPU_TEXTUREFORMAT_R8G8_UNORM
    // SDL_GPU_TEXTUREFORMAT_R8G8_UINT
    pub const RG_U_88 = Root.Color.Color(u8, .RG);
    // SDL_GPU_TEXTUREFORMAT_R8G8_SNORM
    // SDL_GPU_TEXTUREFORMAT_R8G8_INT
    pub const RG_I_88 = Root.Color.Color(i8, .RG);
    // SDL_GPU_TEXTUREFORMAT_R8_UNORM
    // SDL_GPU_TEXTUREFORMAT_A8_UNORM
    // SDL_GPU_TEXTUREFORMAT_R8_UINT
    pub const R_U_8 = Root.Color.Color(u8, .R);
    pub const ABGR_U_8888 = Root.Color.Color(u8, .ABGR);
    pub const ARGB_U_8888 = Root.Color.Color(u8, .ARGB);

    pub const Opaque16 = extern struct {
        raw: u16,
    };
    pub const Opaque8 = extern struct {
        raw: u8,
    };
    pub const Opaque24 = extern struct {
        raw: [3]u8,
    };
    pub const Opaque32 = extern struct {
        raw: u32,
    };
    pub const D16 = extern struct {
        depth: u16,
    };
    pub const D8 = extern struct {
        depth: u8,
    };
    pub const D_U_32 = extern struct {
        depth: u32,
    };
    pub const D_U_16 = extern struct {
        depth: u16,
    };
    pub const D_F_32 = extern struct {
        depth: f32,
    };

    pub const NotImplemented = void;
};

pub const DisplayMode = extern struct {
    display: DisplayID = DisplayID{},
    pixel_format: PixelFormat = .UNKNOWN,
    width: c_int = 0,
    height: c_int = 0,
    pixel_density: f32 = 0.0,
    refresh_rate: f32 = 0.0,
    refresh_rate_numerator: c_int = 0,
    refresh_rate_denominator: c_int = 0,
    // VERIFY(rule 4.1): this must remain a pointer; using ?DisplayModeData by
    // value changed the struct size/ABI.
    data: ?*DisplayModeData = null,

    pub const to_c_ptr = c_non_opaque_conversions(DisplayMode, C.SDL_DisplayMode).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(DisplayMode, C.SDL_DisplayMode).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(DisplayMode, C.SDL_DisplayMode).to_c;
    pub const from_c = c_non_opaque_conversions(DisplayMode, C.SDL_DisplayMode).from_c;
};

pub const SystemTheme = enum(c_uint) {
    UNKNOWN = C.SDL_SYSTEM_THEME_UNKNOWN,
    LIGHT = C.SDL_SYSTEM_THEME_LIGHT,
    DARK = C.SDL_SYSTEM_THEME_DARK,

    pub const to_c = c_enum_conversions(SystemTheme, C.SDL_SystemTheme).to_c;
    pub const from_c = c_enum_conversions(SystemTheme, C.SDL_SystemTheme).from_c;
};

pub const Window = opaque {
    pub const to_c_ptr = c_opaque_conversions(Window, C.SDL_Window).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Window, C.SDL_Window).from_c_ptr;
    pub fn try_get_display_id(self: *Window) Error!DisplayID {
        return DisplayID{ .id = try nonzero_or_null_err(C.SDL_GetDisplayForWindow(self.to_c_ptr())) };
    }
    pub fn get_pixel_density(self: *Window) f32 {
        return C.SDL_GetWindowPixelDensity(self.to_c_ptr());
    }
    pub fn get_display_scale(self: *Window) f32 {
        return C.SDL_GetWindowDisplayScale(self.to_c_ptr());
    }
    pub fn get_fullscreen_display_mode(self: *Window) FullscreenMode {
        // VERIFY: this passed the wrapper pointer directly and did not convert
        // the returned C display-mode pointer.
        const mode_ptr = C.SDL_GetWindowFullscreenMode(self.to_c_ptr());
        return FullscreenMode{ .mode = if (mode_ptr) |ptr| @ptrCast(@alignCast(ptr)) else null };
    }
    pub fn set_fullscreen_display_mode(self: *Window, mode: FullscreenMode) Error!void {
        return ok_or_fail_err(C.SDL_SetWindowFullscreenMode(self.to_c_ptr(), @ptrCast(@alignCast(mode.mode))));
    }
    // VERIFY(rule 11.5): size is an out-parameter paired with the returned
    // pointer, so return a slice instead of accepting an immutable size value.
    pub fn get_icc_profile(self: *Window) Error![]const u8 {
        var size: usize = 0;
        const ptr = try ptr_cast_or_null_err([*]const u8, C.SDL_GetWindowICCProfile(self.to_c_ptr(), &size));
        return ptr[0..size];
    }
    pub fn get_pixel_format(self: *Window) PixelFormat {
        return PixelFormat.from_c(C.SDL_GetWindowPixelFormat(self.to_c_ptr()));
    }
    pub fn get_all_windows() Error!WindowList {
        var len: c_int = 0;
        return WindowList{ .list = (try ptr_cast_or_null_err([*]*Window, C.SDL_GetWindows(&len)))[0..@intCast(len)] };
    }
    pub fn create(options: CreateWindowOptions) Error!*Window {
        return ptr_cast_or_fail_err(*Window, C.SDL_CreateWindow(options.title.ptr, options.size.x, options.size.y, options.flags.raw));
    }
    pub fn create_popup_window(parent: *Window, options: CreatePopupWindowOptions) Error!*Window {
        // VERIFY: the option struct exposes offset/size, and the C flags
        // parameter is the raw integer.
        return ptr_cast_or_fail_err(*Window, C.SDL_CreatePopupWindow(parent.to_c_ptr(), options.offset.x, options.offset.y, options.size.x, options.size.y, options.flags.raw));
    }
    pub fn create_window_with_properties(properties: PropertiesID) Error!*Window {
        return ptr_cast_or_fail_err(*Window, C.SDL_CreateWindowWithProperties(properties.id));
    }
    pub fn get_id(self: *Window) Error!WindowID {
        return WindowID{ .id = try nonzero_or_null_err(C.SDL_GetWindowID(self.to_c_ptr())) };
    }
    pub fn get_parent_window(self: *Window) Error!*Window {
        return ptr_cast_or_null_err(*Window, C.SDL_GetWindowParent(self.to_c_ptr()));
    }
    pub fn get_properties(self: *Window) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetWindowProperties(self.to_c_ptr())) };
    }
    pub fn get_flags(self: *Window) WindowFlags {
        return WindowFlags{ .raw = C.SDL_GetWindowFlags(self.to_c_ptr()) };
    }
    pub fn set_title(self: *Window, title: [:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowTitle(self.to_c_ptr(), title.ptr));
    }
    pub fn get_title(self: *Window) [*:0]const u8 {
        return @ptrCast(@alignCast(C.SDL_GetWindowTitle(self.to_c_ptr())));
    }
    pub fn set_window_icon(self: *Window, icon: *Surface) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowIcon(self.to_c_ptr(), @ptrCast(@alignCast(icon))));
    }
    pub fn set_window_position(self: *Window, pos: Vec2i) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowPosition(self.to_c_ptr(), pos.x, pos.y));
    }
    pub fn get_window_position(self: *Window) Error!Vec2i {
        var point = Vec2i{};
        try ok_or_null_err(C.SDL_GetWindowPosition(self.to_c_ptr(), &point.x, &point.y));
        return point;
    }
    pub fn set_size(self: *Window, size: Vec2i) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowSize(self.to_c_ptr(), size.x, size.y));
    }
    pub fn get_size(self: *Window) Error!Vec2i {
        var size = Vec2i.ZERO;
        try ok_or_null_err(C.SDL_GetWindowSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn get_safe_area(self: *Window) Error!Rect {
        var rect = Rect{};
        try ok_or_null_err(C.SDL_GetWindowSafeArea(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
        return rect;
    }
    pub fn set_aspect_ratio(self: *Window, aspect_range: AspectRange) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowAspectRatio(self.to_c_ptr(), aspect_range.min, aspect_range.max));
    }
    pub fn get_aspect_ratio(self: *Window) Error!AspectRange {
        var ratio = AspectRange{};
        // VERIFY: this called SDL_SetWindowAspectRatio while reading values.
        try ok_or_null_err(C.SDL_GetWindowAspectRatio(self.to_c_ptr(), &ratio.min, &ratio.max));
        return ratio;
    }
    pub fn get_border_sizes(self: *Window) Error!BorderSizes {
        var sizes = BorderSizes{};
        try ok_or_null_err(C.SDL_GetWindowBordersSize(self.to_c_ptr(), &sizes.top, &sizes.left, &sizes.bottom, &sizes.right));
        return sizes;
    }
    pub fn get_size_in_pixels(self: *Window) Error!Vec2i {
        var size = Vec2i{};
        try ok_or_null_err(C.SDL_GetWindowSizeInPixels(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn set_minimum_size(self: *Window, size: Vec2i) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowMinimumSize(self.to_c_ptr(), size.x, size.y));
    }
    pub fn get_minimum_size(self: *Window) Error!Vec2i {
        var size = Vec2i{};
        try ok_or_null_err(C.SDL_GetWindowMinimumSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn set_maximum_size(self: *Window, size: Vec2i) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowMaximumSize(self.to_c_ptr(), size.x, size.y));
    }
    pub fn get_maximum_size(self: *Window) Error!Vec2i {
        var size = Vec2i{};
        try ok_or_null_err(C.SDL_GetWindowMaximumSize(self.to_c_ptr(), &size.x, &size.y));
        return size;
    }
    pub fn set_bordered(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowBordered(self.to_c_ptr(), state));
    }
    pub fn set_resizable(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowResizable(self.to_c_ptr(), state));
    }
    pub fn set_always_on_top(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowAlwaysOnTop(self.to_c_ptr(), state));
    }
    pub fn show(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_ShowWindow(self.to_c_ptr()));
    }
    pub fn hide(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_HideWindow(self.to_c_ptr()));
    }
    pub fn raise(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_RaiseWindow(self.to_c_ptr()));
    }
    pub fn maximize(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_MaximizeWindow(self.to_c_ptr()));
    }
    pub fn minimize(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_MinimizeWindow(self.to_c_ptr()));
    }
    pub fn restore(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_RestoreWindow(self.to_c_ptr()));
    }
    pub fn set_fullscreen(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowFullscreen(self.to_c_ptr(), state));
    }
    pub fn sync(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SyncWindow(self.to_c_ptr()));
    }
    pub fn has_surface(self: *Window) bool {
        return C.SDL_WindowHasSurface(self.to_c_ptr());
    }
    pub fn get_surface(self: *Window) Error!*Surface {
        return ptr_cast_or_null_err(*Surface, C.SDL_GetWindowSurface(self.to_c_ptr()));
    }
    pub fn set_surface_vsync(self: *Window, vsync: VSync) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowSurfaceVSync(self.to_c_ptr(), vsync.to_c()));
    }
    pub fn get_surface_vsync(self: *Window) Error!VSync {
        var int: c_int = 0;
        try ok_or_fail_err(C.SDL_GetWindowSurfaceVSync(self.to_c_ptr(), &int));
        return VSync.from_c(int);
    }
    pub fn update_surface(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_UpdateWindowSurface(self.to_c_ptr()));
    }
    pub fn update_surface_rects(self: *Window, rects: []const Rect) Error!void {
        try ok_or_fail_err(C.SDL_UpdateWindowSurfaceRects(self.to_c_ptr(), @ptrCast(@alignCast(rects.ptr)), @intCast(rects.len)));
    }
    pub fn destroy_surface(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_DestroyWindowSurface(self.to_c_ptr()));
    }
    pub fn set_keyboard_grab(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowKeyboardGrab(self.to_c_ptr(), state));
    }
    pub fn set_mouse_grab(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowMouseGrab(self.to_c_ptr(), state));
    }
    pub fn is_keyboard_grabbed(self: *Window) bool {
        return C.SDL_GetWindowKeyboardGrab(self.to_c_ptr());
    }
    pub fn is_mouse_grabbed(self: *Window) bool {
        return C.SDL_GetWindowMouseGrab(self.to_c_ptr());
    }
    pub fn get_window_that_has_grab() Error!*Window {
        return ptr_cast_or_null_err(*Window, C.SDL_GetGrabbedWindow());
    }
    pub fn set_mouse_confine_rect(self: *Window, rect: Rect) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowMouseRect(self.to_c_ptr(), @ptrCast(@alignCast(&rect))));
    }
    pub fn clear_mouse_confine_rect(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowMouseRect(self.to_c_ptr(), null));
    }
    pub fn get_mouse_confine_rect(self: *Window) Error!Rect {
        // VERIFY: SDL_GetWindowMouseRect returns a const pointer.
        const rect_ptr = try ptr_cast_or_null_err(*const Rect, C.SDL_GetWindowMouseRect(self.to_c_ptr()));
        return rect_ptr.*;
    }
    pub fn set_opacity(self: *Window, opacity: f32) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowOpacity(self.to_c_ptr(), opacity));
    }
    pub fn get_opacity(self: *Window) f32 {
        return C.SDL_GetWindowOpacity(self.to_c_ptr());
    }
    pub fn set_parent(self: *Window, parent: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowParent(self.to_c_ptr(), parent.to_c_ptr()));
    }
    pub fn clear_parent(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowParent(self.to_c_ptr(), null));
    }
    pub fn set_modal(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowModal(self.to_c_ptr(), state));
    }
    pub fn set_focusable(self: *Window, state: bool) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowFocusable(self.to_c_ptr(), state));
    }
    pub fn show_system_menu(self: *Window, pos: Vec2i) Error!void {
        try ok_or_fail_err(C.SDL_ShowWindowSystemMenu(self.to_c_ptr(), pos.x, pos.y));
    }
    pub fn set_custom_hittest(self: *Window, hittest_fn: *const WindowHittestFn, data: ?*anyopaque) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowHitTest(self.to_c_ptr(), @ptrCast(@alignCast(hittest_fn)), data));
    }
    pub fn clear_custom_hittest(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowHitTest(self.to_c_ptr(), null, null));
    }
    pub fn set_window_shape(self: *Window, shape: *Surface) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowShape(self.to_c_ptr(), @ptrCast(@alignCast(shape))));
    }
    pub fn clear_window_shape(self: *Window) Error!void {
        try ok_or_fail_err(C.SDL_SetWindowShape(self.to_c_ptr(), null));
    }
    pub fn flash_window(self: *Window, mode: FlashMode) Error!void {
        try ok_or_fail_err(C.SDL_FlashWindow(self.to_c_ptr(), mode.to_c()));
    }
    pub fn destroy(self: *Window) void {
        C.SDL_DestroyWindow(self.to_c_ptr());
    }
    pub fn create_renderer(self: *Window) Error!*Renderer {
        return ptr_cast_or_fail_err(*Renderer, C.SDL_CreateRenderer(self.to_c_ptr(), null));
    }
    pub fn create_renderer_with_name(self: *Window, name: [*:0]const u8) Error!*Renderer {
        return ptr_cast_or_fail_err(*Renderer, C.SDL_CreateRenderer(self.to_c_ptr(), name));
    }
    pub fn get_renderer(self: *Window) Error!*Renderer {
        return ptr_cast_or_null_err(*Renderer, C.SDL_GetRenderer(self.to_c_ptr()));
    }
    pub fn set_mouse_mode_relative(self: *Window, state: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetWindowRelativeMouseMode(self.to_c_ptr(), state));
    }
    pub fn is_mouse_mode_relative(self: *Window) bool {
        return C.SDL_GetWindowRelativeMouseMode(self.to_c_ptr());
    }
    pub fn warp_mouse_position(self: *Window, pos: Vec2f) void {
        C.SDL_WarpMouseInWindow(self.to_c_ptr(), pos.x, pos.y);
    }
    pub fn start_text_input(self: *Window) Error!void {
        return ok_or_fail_err(C.SDL_StartTextInput(self.to_c_ptr()));
    }
    pub fn start_text_input_with_properties(self: *Window, properties: PropertiesID) Error!void {
        return ok_or_fail_err(C.SDL_StartTextInputWithProperties(self.to_c_ptr(), properties.id));
    }
    pub fn is_text_input_active(self: *Window) bool {
        return C.SDL_TextInputActive(self.to_c_ptr());
    }
    pub fn stop_text_input(self: *Window) Error!void {
        return ok_or_fail_err(C.SDL_StopTextInput(self.to_c_ptr()));
    }
    pub fn clear_composition(self: *Window) Error!void {
        return ok_or_fail_err(C.SDL_ClearComposition(self.to_c_ptr()));
    }
    pub fn set_text_input_area(self: *Window, rect: ?*const Rect, cursor_offset: c_int) Error!void {
        const rect_ptr: ?*const C.SDL_Rect = if (rect) |r| @ptrCast(@alignCast(r)) else null;
        return ok_or_fail_err(C.SDL_SetTextInputArea(self.to_c_ptr(), rect_ptr, cursor_offset));
    }
    pub fn get_text_input_area(self: *Window) Error!struct { rect: Rect, cursor_offset: c_int } {
        var rect = Rect{};
        var cursor_offset: c_int = 0;
        try ok_or_fail_err(C.SDL_GetTextInputArea(self.to_c_ptr(), @ptrCast(@alignCast(&rect)), &cursor_offset));
        return .{ .rect = rect, .cursor_offset = cursor_offset };
    }
    pub fn is_screen_keyboard_shown(self: *Window) bool {
        return C.SDL_ScreenKeyboardShown(self.to_c_ptr());
    }
    pub fn show_simple_message_box(self: *Window, flags: MessageBoxFlags, title: [:0]const u8, message: [:0]const u8) Error!void {
        return MessageBoxData.show_simple(flags, title, message, self);
    }
    pub fn create_gl_context(self: *Window) Error!*GlContext {
        return ptr_cast_or_fail_err(*GlContext, C.SDL_GL_CreateContext(self.to_c_ptr()));
    }
    pub fn make_gl_context_current(self: *Window, context: ?*GlContext) Error!void {
        const context_ptr: ?*C.struct_SDL_GLContextState = if (context) |c| c.to_c_ptr() else null;
        return ok_or_fail_err(C.SDL_GL_MakeCurrent(self.to_c_ptr(), context_ptr));
    }
    pub fn swap_gl_window(self: *Window) Error!void {
        return ok_or_fail_err(C.SDL_GL_SwapWindow(self.to_c_ptr()));
    }
    pub fn create_metal_view(self: *Window) Error!*MetalView {
        return MetalView.create(self);
    }

    pub const CreateProps = struct {
        pub const ALWAYS_ON_TOP = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_ALWAYS_ON_TOP_BOOLEAN);
        pub const BORDERLESS = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_BORDERLESS_BOOLEAN);
        pub const FOCUSABLE = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_FOCUSABLE_BOOLEAN);
        pub const EXTERNAL_GRAPHICS_CONTEXT = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_EXTERNAL_GRAPHICS_CONTEXT_BOOLEAN);
        pub const FLAGS = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_FLAGS_NUMBER);
        pub const FULLSCREEN = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_FULLSCREEN_BOOLEAN);
        pub const HEIGHT = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_HEIGHT_NUMBER);
        pub const HIDDEN = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_HIDDEN_BOOLEAN);
        pub const HIGH_PIXEL_DENSITY = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_HIGH_PIXEL_DENSITY_BOOLEAN);
        pub const MAXIMIZED = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_MAXIMIZED_BOOLEAN);
        pub const MENU = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_MENU_BOOLEAN);
        pub const METAL = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_METAL_BOOLEAN);
        pub const MINIMIZED = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_MINIMIZED_BOOLEAN);
        pub const MODAL = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_MODAL_BOOLEAN);
        pub const GRAB_MOUSE = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_MOUSE_GRABBED_BOOLEAN);
        pub const OPENGL = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_OPENGL_BOOLEAN);
        pub const PARENT = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_PARENT_POINTER);
        pub const RESIZABLE = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_RESIZABLE_BOOLEAN);
        pub const TITLE = Property.new(.STRING, C.SDL_PROP_WINDOW_CREATE_TITLE_STRING);
        pub const TRANSPARENT = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_TRANSPARENT_BOOLEAN);
        pub const TOOLTIP = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_TOOLTIP_BOOLEAN);
        pub const UTILITY = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_UTILITY_BOOLEAN);
        pub const VULKAN = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_VULKAN_BOOLEAN);
        pub const WIDTH = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_WIDTH_NUMBER);
        pub const X_POS = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_X_NUMBER);
        pub const Y_POS = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_Y_NUMBER);
        pub const POS_DONT_CARE: i64 = @intCast(C.SDL_WINDOWPOS_UNDEFINED);
        pub const POS_CENTERED: i64 = @intCast(C.SDL_WINDOWPOS_CENTERED);
        pub const COCOA_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_COCOA_WINDOW_POINTER);
        pub const COCOA_VIEW = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_COCOA_VIEW_POINTER);
        pub const WAYLAND_SURFACE_ROLE_CUSTOM = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_WAYLAND_SURFACE_ROLE_CUSTOM_BOOLEAN);
        pub const WAYLAND_CREATE_EGL_WINDOW = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_CREATE_WAYLAND_CREATE_EGL_WINDOW_BOOLEAN);
        pub const WAYLAND_WL_SURFACE = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_WAYLAND_WL_SURFACE_POINTER);
        pub const WIN32_HWND = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_WIN32_HWND_POINTER);
        pub const WIN32_PIXEL_FORMAT_HWND = Property.new(.POINTER, C.SDL_PROP_WINDOW_CREATE_WIN32_PIXEL_FORMAT_HWND_POINTER);
        pub const X11WINDOW = Property.new(.INTEGER, C.SDL_PROP_WINDOW_CREATE_X11_WINDOW_NUMBER);
    };

    pub const Props = struct {
        pub const SHAPE = Property.new(.POINTER, C.SDL_PROP_WINDOW_SHAPE_POINTER);
        pub const HDR_ENABLED = Property.new(.BOOLEAN, C.SDL_PROP_WINDOW_HDR_ENABLED_BOOLEAN);
        pub const SDR_WHITE_LEVEL = Property.new(.FLOAT, C.SDL_PROP_WINDOW_SDR_WHITE_LEVEL_FLOAT);
        pub const HDR_HEADROOM = Property.new(.FLOAT, C.SDL_PROP_WINDOW_HDR_HEADROOM_FLOAT);
        pub const ANDROID_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_ANDROID_WINDOW_POINTER);
        pub const ANDROID_SURFACE = Property.new(.POINTER, C.SDL_PROP_WINDOW_ANDROID_SURFACE_POINTER);
        pub const UIKIT_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_UIKIT_WINDOW_POINTER);
        pub const UIKIT_METAL_VIEW_TAG = Property.new(.INTEGER, C.SDL_PROP_WINDOW_UIKIT_METAL_VIEW_TAG_NUMBER);
        pub const UIKIT_OPENGL_FRAMEBUFFER = Property.new(.INTEGER, C.SDL_PROP_WINDOW_UIKIT_OPENGL_FRAMEBUFFER_NUMBER);
        pub const UIKIT_OPENGL_RENDERBUFFER = Property.new(.INTEGER, C.SDL_PROP_WINDOW_UIKIT_OPENGL_RENDERBUFFER_NUMBER);
        pub const UIKIT_OPENGL_RESOLVE_FRAMEBUFFER = Property.new(.INTEGER, C.SDL_PROP_WINDOW_UIKIT_OPENGL_RESOLVE_FRAMEBUFFER_NUMBER);
        pub const KMSDRM_DEVICE_INDEX = Property.new(.INTEGER, C.SDL_PROP_WINDOW_KMSDRM_DEVICE_INDEX_NUMBER);
        pub const KMSDRM_DRM_FD = Property.new(.INTEGER, C.SDL_PROP_WINDOW_KMSDRM_DRM_FD_NUMBER);
        pub const KMSDRM_GBM_DEVICE = Property.new(.POINTER, C.SDL_PROP_WINDOW_KMSDRM_GBM_DEVICE_POINTER);
        pub const COCOA_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_COCOA_WINDOW_POINTER);
        pub const COCOA_METAL_VIEW_TAG = Property.new(.INTEGER, C.SDL_PROP_WINDOW_COCOA_METAL_VIEW_TAG_NUMBER);
        pub const OPENVR_OVERLAY = Property.new(.INTEGER, C.SDL_PROP_WINDOW_OPENVR_OVERLAY_ID);
        pub const VIVANTE_DISPLAY = Property.new(.POINTER, C.SDL_PROP_WINDOW_VIVANTE_DISPLAY_POINTER);
        pub const VIVANTE_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_VIVANTE_WINDOW_POINTER);
        pub const VIVANTE_SURFACE = Property.new(.POINTER, C.SDL_PROP_WINDOW_VIVANTE_SURFACE_POINTER);
        pub const WIN32_HWND = Property.new(.POINTER, C.SDL_PROP_WINDOW_WIN32_HWND_POINTER);
        pub const WIN32_HDC = Property.new(.POINTER, C.SDL_PROP_WINDOW_WIN32_HDC_POINTER);
        pub const WIN32_INSTANCE = Property.new(.POINTER, C.SDL_PROP_WINDOW_WIN32_INSTANCE_POINTER);
        pub const WAYLAND_DISPLAY = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_DISPLAY_POINTER);
        pub const WAYLAND_SURFACE = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_SURFACE_POINTER);
        pub const WAYLAND_VIEWPORT = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_VIEWPORT_POINTER);
        pub const WAYLAND_EGL_WINDOW = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_EGL_WINDOW_POINTER);
        pub const WAYLAND_XDG_SURFACE = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_XDG_SURFACE_POINTER);
        pub const WAYLAND_XDG_TOPLEVEL = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_XDG_TOPLEVEL_POINTER);
        pub const WAYLAND_XDG_TOPLEVEL_EXPORT_HANDLE = Property.new(.STRING, C.SDL_PROP_WINDOW_WAYLAND_XDG_TOPLEVEL_EXPORT_HANDLE_STRING);
        pub const WAYLAND_XDG_POPUP = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_XDG_POPUP_POINTER);
        pub const WAYLAND_XDG_POSITIONER = Property.new(.POINTER, C.SDL_PROP_WINDOW_WAYLAND_XDG_POSITIONER_POINTER);
        pub const X11DISPLAY = Property.new(.POINTER, C.SDL_PROP_WINDOW_X11_DISPLAY_POINTER);
        pub const X11SCREEN = Property.new(.INTEGER, C.SDL_PROP_WINDOW_X11_SCREEN_NUMBER);
        pub const X11WINDOW = Property.new(.INTEGER, C.SDL_PROP_WINDOW_X11_WINDOW_NUMBER);
    };

    pub const TextInputProps = struct {
        pub const TYPE = Property.new(.INTEGER, C.SDL_PROP_TEXTINPUT_TYPE_NUMBER);
        pub const CAPITALIZATION = Property.new(.INTEGER, C.SDL_PROP_TEXTINPUT_CAPITALIZATION_NUMBER);
        pub const AUTOCORRECT = Property.new(.BOOLEAN, C.SDL_PROP_TEXTINPUT_AUTOCORRECT_BOOLEAN);
        pub const MULTILINE = Property.new(.BOOLEAN, C.SDL_PROP_TEXTINPUT_MULTILINE_BOOLEAN);
        pub const ANDROID_INPUTTYPE = Property.new(.INTEGER, C.SDL_PROP_TEXTINPUT_ANDROID_INPUTTYPE_NUMBER);
    };

    pub fn set_fill_document(window: *Window, fill: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetWindowFillDocument(window.to_c_ptr(), fill));
    }
    pub fn set_progress_state(window: *Window, state: ProgressState) Error!void {
        return ok_or_fail_err(C.SDL_SetWindowProgressState(window.to_c_ptr(), state.to_c()));
    }
    pub fn get_progress_state(window: *Window) ProgressState {
        return ProgressState.from_c(C.SDL_GetWindowProgressState(window.to_c_ptr()));
    }
    pub fn set_progress_value(window: *Window, value: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetWindowProgressValue(window.to_c_ptr(), value));
    }
    pub fn get_progress_value(window: *Window) f32 {
        return C.SDL_GetWindowProgressValue(window.to_c_ptr());
    }
};

pub const Keyboard = struct {
    pub fn is_connected() bool {
        return C.SDL_HasKeyboard();
    }
    pub fn get_all() Error!OwnedArray(KeyboardID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetKeyboards(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_focus() ?*Window {
        return @ptrCast(C.SDL_GetKeyboardFocus());
    }
    /// SDL owns the returned array for the lifetime of the application.
    pub fn get_state() []const bool {
        var count: c_int = 0;
        const ptr = C.SDL_GetKeyboardState(&count);
        if (ptr == null or count <= 0) return &[_]bool{};
        return ptr[0..@intCast(count)];
    }
    pub fn reset() void {
        C.SDL_ResetKeyboard();
    }
    pub fn get_mod_state() Keymod {
        return Keymod.from_raw(C.SDL_GetModState());
    }
    pub fn set_mod_state(state: Keymod) void {
        C.SDL_SetModState(state.raw);
    }
    pub fn get_scancode_from_name(name: [:0]const u8) Scancode {
        return Scancode.from_c(C.SDL_GetScancodeFromName(name.ptr));
    }
    pub fn get_keycode_from_name(name: [:0]const u8) Keycode {
        return Keycode.from_c(C.SDL_GetKeyFromName(name.ptr));
    }
    pub fn get_scancode_from_key(key: Keycode, mod_state: ?*Keymod) Scancode {
        const mod_ptr: ?*C.SDL_Keymod = if (mod_state) |m| &m.raw else null;
        return Scancode.from_c(C.SDL_GetScancodeFromKey(key.to_c(), mod_ptr));
    }
    pub fn get_key_from_scancode(scancode: Scancode, mod_state: Keymod, key_event: bool) Keycode {
        return Keycode.from_c(C.SDL_GetKeyFromScancode(scancode.to_c(), mod_state.raw, key_event));
    }
    pub fn get_scancode_name(scancode: Scancode) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetScancodeName(scancode.to_c()));
    }
    pub fn get_key_name(key: Keycode) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetKeyName(key.to_c()));
    }
    pub fn set_scancode_name(scancode: Scancode, name: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetScancodeName(scancode.to_c(), name.ptr));
    }
    pub fn has_screen_keyboard_support() bool {
        return C.SDL_HasScreenKeyboardSupport();
    }
};

pub const TextInputType = enum(C.SDL_TextInputType) {
    TEXT = C.SDL_TEXTINPUT_TYPE_TEXT,
    TEXT_NAME = C.SDL_TEXTINPUT_TYPE_TEXT_NAME,
    TEXT_EMAIL = C.SDL_TEXTINPUT_TYPE_TEXT_EMAIL,
    TEXT_USERNAME = C.SDL_TEXTINPUT_TYPE_TEXT_USERNAME,
    PASSWORD_HIDDEN = C.SDL_TEXTINPUT_TYPE_TEXT_PASSWORD_HIDDEN,
    PASSWORD_VISIBLE = C.SDL_TEXTINPUT_TYPE_TEXT_PASSWORD_VISIBLE,
    NUMBER = C.SDL_TEXTINPUT_TYPE_NUMBER,
    NUMBER_PASSWORD_HIDDEN = C.SDL_TEXTINPUT_TYPE_NUMBER_PASSWORD_HIDDEN,
    NUMBER_PASSWORD_VISIBLE = C.SDL_TEXTINPUT_TYPE_NUMBER_PASSWORD_VISIBLE,

    pub const to_c = c_enum_conversions(TextInputType, C.SDL_TextInputType).to_c;
    pub const from_c = c_enum_conversions(TextInputType, C.SDL_TextInputType).from_c;
};

pub const Capitalization = enum(C.SDL_Capitalization) {
    NONE = C.SDL_CAPITALIZE_NONE,
    SENTENCES = C.SDL_CAPITALIZE_SENTENCES,
    WORDS = C.SDL_CAPITALIZE_WORDS,
    LETTERS = C.SDL_CAPITALIZE_LETTERS,

    pub const to_c = c_enum_conversions(Capitalization, C.SDL_Capitalization).to_c;
    pub const from_c = c_enum_conversions(Capitalization, C.SDL_Capitalization).from_c;
};

pub const FlashMode = enum(C.SDL_FlashOperation) {
    CANCEL = C.SDL_FLASH_CANCEL,
    BRIEFLY = C.SDL_FLASH_BRIEFLY,
    UNTIL_FOCUSED = C.SDL_FLASH_UNTIL_FOCUSED,

    pub const to_c = c_enum_conversions(FlashMode, C.SDL_FlashOperation).to_c;
    pub const from_c = c_enum_conversions(FlashMode, C.SDL_FlashOperation).from_c;
};

pub const WindowHitTestResult = enum(C.SDL_HitTestResult) {
    NORMAL = C.SDL_HITTEST_NORMAL,
    DRAGGABLE = C.SDL_HITTEST_DRAGGABLE,
    RESIZE_TOPLEFT = C.SDL_HITTEST_RESIZE_TOPLEFT,
    RESIZE_TOP = C.SDL_HITTEST_RESIZE_TOP,
    RESIZE_TOPRIGHT = C.SDL_HITTEST_RESIZE_TOPRIGHT,
    RESIZE_RIGHT = C.SDL_HITTEST_RESIZE_RIGHT,
    RESIZE_BOTTOMRIGHT = C.SDL_HITTEST_RESIZE_BOTTOMRIGHT,
    RESIZE_BOTTOM = C.SDL_HITTEST_RESIZE_BOTTOM,
    RESIZE_BOTTOMLEFT = C.SDL_HITTEST_RESIZE_BOTTOMLEFT,
    RESIZE_LEFT = C.SDL_HITTEST_RESIZE_LEFT,

    pub const to_c = c_enum_conversions(WindowHitTestResult, C.SDL_HitTestResult).to_c;
    pub const from_c = c_enum_conversions(WindowHitTestResult, C.SDL_HitTestResult).from_c;
};

pub const WindowHittestFn = fn (window: *Window, test_point: *Vec2i, custom_data: ?*anyopaque) callconv(.c) WindowHitTestResult;

pub const VSync = enum(c_int) {
    adaptive = C.SDL_WINDOW_SURFACE_VSYNC_ADAPTIVE,
    disabled = C.SDL_WINDOW_SURFACE_VSYNC_DISABLED,
    _,

    pub fn every_n_frames(n: c_int) VSync {
        return @fromBackingInt(@intCast(n));
    }

    pub const to_c = c_enum_conversions(VSync, c_int).to_c;
    pub const from_c = c_enum_conversions(VSync, c_int).from_c;
};

// VERIFY(rule 8.1): SDL_GetWindowBordersSize returns c_int values.
pub const BorderSizes = extern struct {
    top: c_int = 0,
    left: c_int = 0,
    bottom: c_int = 0,
    right: c_int = 0,
};

pub const AspectRange = extern struct {
    min: f32 = 0.1,
    max: f32 = 10.0,
};

pub const CreateWindowOptions = struct {
    title: [:0]const u8 = "New Window",
    flags: WindowFlags = WindowFlags{},
    size: Vec2i = Vec2i.new(800, 600),
};

pub const CreatePopupWindowOptions = extern struct {
    flags: WindowFlags = WindowFlags{},
    offset: Vec2i = Vec2i.ZERO,
    size: Vec2i = Vec2i.new(400, 300),
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const WindowList = struct {
    // VERIFY: SDL_GetWindows returns an array of pointers; a slice of the
    // opaque Window type itself is not a valid element type.
    list: []*Window,

    pub fn free(self: WindowList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

/// Helper struct for SDL functions that take a `?*DisplayMode` where:
/// - `null` == borderless fullscreen
/// - `*DisplayMode` == exclusive fullscreen using the specified mode
pub const FullscreenMode = extern struct {
    mode: ?*const DisplayMode,

    pub fn borderless() FullscreenMode {
        return FullscreenMode{ .mode = null };
    }
    pub fn exclusive(mode: *DisplayMode) FullscreenMode {
        return FullscreenMode{ .mode = mode };
    }

    pub fn is_borderless(self: FullscreenMode) bool {
        return self.mode == null;
    }
    pub fn is_exclusive(self: FullscreenMode) bool {
        return self.mode != null;
    }
};

pub const WindowICCProfile = opaque {};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const DisplayModeList = struct {
    modes: []*DisplayMode,

    pub fn free(self: DisplayModeList) void {
        Mem.free(@ptrCast(self.modes.ptr));
    }
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const DisplayList = struct {
    ids: []DisplayID,

    pub fn free(self: DisplayList) void {
        Mem.free(@ptrCast(self.ids.ptr));
    }
};

pub const WindowFlags = Root.Flags.SingleBitFlags(.TAGS_ARE_FLAG_VALUES, enum(u64) {
    FULLSCREEN = C.SDL_WINDOW_FULLSCREEN,
    OPENGL = C.SDL_WINDOW_OPENGL,
    OCCLUDED = C.SDL_WINDOW_OCCLUDED,
    HIDDEN = C.SDL_WINDOW_HIDDEN,
    BORDERLESS = C.SDL_WINDOW_BORDERLESS,
    RESIZABLE = C.SDL_WINDOW_RESIZABLE,
    MINIMIZED = C.SDL_WINDOW_MINIMIZED,
    MAXIMIZED = C.SDL_WINDOW_MAXIMIZED,
    MOUSE_GRABBED = C.SDL_WINDOW_MOUSE_GRABBED,
    INPUT_FOCUS = C.SDL_WINDOW_INPUT_FOCUS,
    MOUSE_FOCUS = C.SDL_WINDOW_MOUSE_FOCUS,
    EXTERNAL = C.SDL_WINDOW_EXTERNAL,
    MODAL = C.SDL_WINDOW_MODAL,
    HIGH_PIXEL_DENSITY = C.SDL_WINDOW_HIGH_PIXEL_DENSITY,
    MOUSE_CAPTURE = C.SDL_WINDOW_MOUSE_CAPTURE,
    MOUSE_RELATIVE_MODE = C.SDL_WINDOW_MOUSE_RELATIVE_MODE,
    ALWAYS_ON_TOP = C.SDL_WINDOW_ALWAYS_ON_TOP,
    UTILITY = C.SDL_WINDOW_UTILITY,
    TOOLTIP = C.SDL_WINDOW_TOOLTIP,
    POPUP_MENU = C.SDL_WINDOW_POPUP_MENU,
    KEYBOARD_GRABBED = C.SDL_WINDOW_KEYBOARD_GRABBED,
    VULKAN = C.SDL_WINDOW_VULKAN,
    METAL = C.SDL_WINDOW_METAL,
    TRANSPARENT = C.SDL_WINDOW_TRANSPARENT,
    NOT_FOCUSABLE = C.SDL_WINDOW_NOT_FOCUSABLE,
});

/// Helper struct for SDL functions that expect a `?*IRect` where:
/// - `null` == use entire area
/// - `*IRect` == use this rect area
pub const IArea = extern struct {
    rect_ptr: ?*Rect = null,

    pub inline fn rect(r: *Rect) IArea {
        return IArea{ .rect_ptr = r };
    }
    pub inline fn entire_area() IArea {
        return ENTIRE_AREA;
    }
    pub const ENTIRE_AREA = IArea{ .rect_ptr = null };

    // VERIFY(rule 4.4): the helpers take IArea by value, so this must accept a
    // const pointer.
    inline fn to_c(self: *const IArea) ?*C.SDL_Rect {
        return @ptrCast(@alignCast(self.rect_ptr));
    }
};

/// Helper struct for SDL functions that expect a `?*FRect` where:
/// - `null` == use entire area
/// - `*FRect` == use this rect area
pub const FArea = extern struct {
    rect_ptr: ?*const RectF = null,

    pub inline fn rect(r: *const RectF) FArea {
        return FArea{ .rect_ptr = r };
    }
    pub inline fn entire_area() FArea {
        return ENTIRE_AREA;
    }
    pub const ENTIRE_AREA = FArea{ .rect_ptr = null };
};

/// Helper struct for SDL functions that expect both a
/// `f32` ratio and `ScaleMode(u32)` mode
pub const Scale = extern struct {
    ratio: f32 = 1.0,
    mode: ScaleMode = .NEAREST,

    pub inline fn none() Scale {
        return Scale{ .ratio = 1.0, .mode = .NEAREST };
    }
    pub inline fn linear(ratio: f32) Scale {
        return Scale{ .ratio = ratio, .mode = .LINEAR };
    }
    pub inline fn nearest(ratio: f32) Scale {
        return Scale{ .ratio = ratio, .mode = .NEAREST };
    }
};

pub const ColorPalette = opaque {
    pub const to_c_ptr = c_opaque_conversions(ColorPalette, C.SDL_Palette).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(ColorPalette, C.SDL_Palette).to_c_ptr_const;
    pub const from_c_ptr = c_opaque_conversions(ColorPalette, C.SDL_Palette).from_c_ptr;

    pub fn colors(self: *ColorPalette) []const Color {
        const c = self.to_c_ptr();
        const ptr: ?[*]C.SDL_Color = c.colors;
        if (ptr) |good_ptr| {
            return @as([*]const Color, @ptrCast(@alignCast(good_ptr)))[0..@intCast(c.ncolors)];
        }
        return &.{};
    }
    pub fn version(self: *ColorPalette) u32 {
        return self.to_c_ptr().version;
    }
    pub fn refcount(self: *ColorPalette) c_int {
        return self.to_c_ptr().refcount;
    }
    pub fn create(color_count: c_int) Error!*ColorPalette {
        return ptr_cast_or_fail_err(*ColorPalette, C.SDL_CreatePalette(color_count));
    }
    pub fn set_colors(self: *ColorPalette, new_colors: []const Color, first_color: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetPaletteColors(self.to_c_ptr(), @ptrCast(new_colors.ptr), first_color, @intCast(new_colors.len)));
    }
    pub fn destroy(self: *ColorPalette) void {
        C.SDL_DestroyPalette(self.to_c_ptr());
    }
};

pub const Colorspace = enum(C.SDL_Colorspace) {
    UNKNOWN = C.SDL_COLORSPACE_UNKNOWN,
    SRGB = C.SDL_COLORSPACE_SRGB,
    SRGB_LINEAR = C.SDL_COLORSPACE_SRGB_LINEAR,
    HDR10 = C.SDL_COLORSPACE_HDR10,
    JPEG = C.SDL_COLORSPACE_JPEG,
    BT601_LIMITED = C.SDL_COLORSPACE_BT601_LIMITED,
    BT601_FULL = C.SDL_COLORSPACE_BT601_FULL,
    BT709_LIMITED = C.SDL_COLORSPACE_BT709_LIMITED,
    BT709_FULL = C.SDL_COLORSPACE_BT709_FULL,
    BT2020_LIMITED = C.SDL_COLORSPACE_BT2020_LIMITED,
    BT2020_FULL = C.SDL_COLORSPACE_BT2020_FULL,
    _,

    // VERIFY: SDL_COLORSPACE_RGB_DEFAULT and SDL_COLORSPACE_YUV_DEFAULT are
    // aliases of existing enum values, so they cannot be separate tags.
    pub const RGB_DEFAULT: Colorspace = .SRGB;
    pub const YUV_DEFAULT: Colorspace = .BT601_LIMITED;

    pub const to_c = c_enum_conversions(Colorspace, C.SDL_Colorspace).to_c;
    pub const from_c = c_enum_conversions(Colorspace, C.SDL_Colorspace).from_c;

    pub fn custom(color_type: ColorType, range: ColorRange, primaries: ColorPrimaries, transfer: TransferCharacteristics, matrix: MatrixCoefficients, chroma_loc: ChromaLocation) Colorspace {
        return Colorspace.from_c(C.SDL_DEFINE_COLORSPACE(color_type.to_c(), range.to_c(), primaries.to_c(), transfer.to_c(), matrix.to_c(), chroma_loc.to_c()));
    }

    pub fn get_type(self: Colorspace) ColorType {
        return ColorType.from_c(C.SDL_COLORSPACETYPE(self.to_c()));
    }
    pub fn get_range(self: Colorspace) ColorRange {
        return ColorRange.from_c(C.SDL_COLORSPACERANGE(self.to_c()));
    }
    pub fn get_chroma(self: Colorspace) ChromaLocation {
        // VERIFY: this used SDL_COLORSPACERANGE instead of
        // SDL_COLORSPACECHROMA.
        return ChromaLocation.from_c(C.SDL_COLORSPACECHROMA(self.to_c()));
    }
    pub fn get_primaries(self: Colorspace) ColorPrimaries {
        return ColorPrimaries.from_c(C.SDL_COLORSPACEPRIMARIES(self.to_c()));
    }
    pub fn get_transfer(self: Colorspace) TransferCharacteristics {
        return TransferCharacteristics.from_c(C.SDL_COLORSPACETRANSFER(self.to_c()));
    }
    pub fn get_matrix(self: Colorspace) MatrixCoefficients {
        return MatrixCoefficients.from_c(C.SDL_COLORSPACEMATRIX(self.to_c()));
    }

    pub fn matrix_is_bt601(self: Colorspace) bool {
        return C.SDL_ISCOLORSPACE_MATRIX_BT601(self.to_c());
    }
    pub fn matrix_is_bt709(self: Colorspace) bool {
        return C.SDL_ISCOLORSPACE_MATRIX_BT709(self.to_c());
    }
    pub fn matrix_is_bt2020_ncl(self: Colorspace) bool {
        return C.SDL_ISCOLORSPACE_MATRIX_BT2020_NCL(self.to_c());
    }
    pub fn has_limited_range(self: Colorspace) bool {
        return C.SDL_ISCOLORSPACE_LIMITED_RANGE(self.to_c());
    }
    pub fn has_full_range(self: Colorspace) bool {
        return C.SDL_ISCOLORSPACE_FULL_RANGE(self.to_c());
    }
};

pub const MetalLayer = opaque {};
pub const MetalCommandEncoder = opaque {};

pub const IndexType = enum(c_int) {
    U8 = 1,
    U16 = 2,
    U32 = 4,

    pub const to_c = c_enum_conversions(IndexType, c_int).to_c;
    pub const from_c = c_enum_conversions(IndexType, c_int).from_c;
};

pub const AppResult = enum(C.SDL_AppResult) {
    CONTINUE = C.SDL_APP_CONTINUE,
    CLOSE_NORMAL = C.SDL_APP_SUCCESS,
    CLOSE_ERROR = C.SDL_APP_FAILURE,

    pub const to_c = c_enum_conversions(AppResult, C.SDL_AppResult).to_c;
    pub const from_c = c_enum_conversions(AppResult, C.SDL_AppResult).from_c;
};

pub const LogicalPresentationMode = enum(C.SDL_RendererLogicalPresentation) {
    DISABLED = C.SDL_LOGICAL_PRESENTATION_DISABLED,
    STRETCH = C.SDL_LOGICAL_PRESENTATION_STRETCH,
    LETTERBOX = C.SDL_LOGICAL_PRESENTATION_LETTERBOX,
    OVERSCAN = C.SDL_LOGICAL_PRESENTATION_OVERSCAN,
    INTEGER_SCALE = C.SDL_LOGICAL_PRESENTATION_INTEGER_SCALE,

    // VERIFY: these conversions were instantiated with AppResult instead of
    // LogicalPresentationMode.
    pub const to_c = c_enum_conversions(LogicalPresentationMode, C.SDL_RendererLogicalPresentation).to_c;
    pub const from_c = c_enum_conversions(LogicalPresentationMode, C.SDL_RendererLogicalPresentation).from_c;
};

pub const LogicalPresentation = extern struct {
    size: Vec2i = Vec2i{},
    mode: LogicalPresentationMode = .DISABLED,

    pub fn new(mode: LogicalPresentationMode, size: Vec2i) LogicalPresentation {
        return LogicalPresentation{
            .mode = mode,
            .size = size,
        };
    }
    pub fn new_xy(mode: LogicalPresentationMode, x: c_int, y: c_int) LogicalPresentation {
        return LogicalPresentation{
            .mode = mode,
            .size = Vec2i.new(x, y),
        };
    }
};

pub const ScaleMode = enum(c_int) {
    INVALID = C.SDL_SCALEMODE_INVALID,
    NEAREST = C.SDL_SCALEMODE_NEAREST,
    LINEAR = C.SDL_SCALEMODE_LINEAR,

    // VERIFY: the wrapper enum is backed by c_int, matching SDL_ScaleMode.
    inline fn to_c(self: ScaleMode) c_int {
        return @backingInt(self);
    }
    inline fn from_c(val: c_int) ScaleMode {
        return @fromBackingInt(@intCast(val));
    }
};

pub const Audio = struct {
    pub fn get_current_audio_driver() Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetCurrentAudioDriver());
    }
    pub fn get_num_audio_drivers() c_int {
        return C.SDL_GetNumAudioDrivers();
    }
    pub fn get_audio_driver(index: c_int) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetAudioDriver(index));
    }

    pub const Wave = struct {
        spec: AudioSpec,
        data: OwnedBytes,
    };

    pub fn load_wav(path: [:0]const u8) Error!Wave {
        var spec = AudioSpec{};
        var data: [*c]u8 = null;
        var length: u32 = 0;
        try ok_or_fail_err(C.SDL_LoadWAV(path.ptr, spec.to_c_ptr(), &data, &length));
        return .{ .spec = spec, .data = .{ .ptr = @ptrCast(data), .len = length } };
    }
    pub fn mix_audio(dst: []u8, src: []const u8, format: AudioFormat, volume: f32) Error!void {
        assert(src.len <= dst.len);
        return ok_or_fail_err(C.SDL_MixAudio(dst.ptr, src.ptr, format.to_c(), @intCast(src.len), volume));
    }
    pub fn convert_samples(source_spec: *const AudioSpec, source_data: []const u8, dest_spec: *const AudioSpec) Error!OwnedBytes {
        var out: [*c]u8 = null;
        var out_len: c_int = 0;
        try ok_or_fail_err(C.SDL_ConvertAudioSamples(@ptrCast(source_spec), source_data.ptr, @intCast(source_data.len), @ptrCast(dest_spec), &out, &out_len));
        if (out == null or out_len < 0) return Error.SDL_operation_failure;
        return .{ .ptr = @ptrCast(out), .len = @intCast(out_len) };
    }
    pub fn get_format_name(format: AudioFormat) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetAudioFormatName(format.to_c()));
    }
    pub fn get_silence_value(format: AudioFormat) c_int {
        return C.SDL_GetSilenceValueForFormat(format.to_c());
    }
};

pub const ColorPrimaries = enum(c_uint) {
    UNKNOWN = C.SDL_COLOR_PRIMARIES_UNKNOWN,
    BT709 = C.SDL_COLOR_PRIMARIES_BT709,
    UNSPECIFIED = C.SDL_COLOR_PRIMARIES_UNSPECIFIED,
    BT470M = C.SDL_COLOR_PRIMARIES_BT470M,
    BT470BG = C.SDL_COLOR_PRIMARIES_BT470BG,
    BT601 = C.SDL_COLOR_PRIMARIES_BT601,
    SMPTE240 = C.SDL_COLOR_PRIMARIES_SMPTE240,
    GENERIC_FILM = C.SDL_COLOR_PRIMARIES_GENERIC_FILM,
    BT2020 = C.SDL_COLOR_PRIMARIES_BT2020,
    XYZ = C.SDL_COLOR_PRIMARIES_XYZ,
    SMPTE431 = C.SDL_COLOR_PRIMARIES_SMPTE431,
    SMPTE432 = C.SDL_COLOR_PRIMARIES_SMPTE432,
    EBU3213 = C.SDL_COLOR_PRIMARIES_EBU3213,
    CUSTOM = C.SDL_COLOR_PRIMARIES_CUSTOM,

    pub const to_c = c_enum_conversions(ColorPrimaries, c_uint).to_c;
    pub const from_c = c_enum_conversions(ColorPrimaries, c_uint).from_c;
};

pub const TransferCharacteristics = enum(C.SDL_TransferCharacteristics) {
    UNKNOWN = C.SDL_TRANSFER_CHARACTERISTICS_UNKNOWN,
    BT709 = C.SDL_TRANSFER_CHARACTERISTICS_BT709,
    UNSPECIFIED = C.SDL_TRANSFER_CHARACTERISTICS_UNSPECIFIED,
    GAMMA22 = C.SDL_TRANSFER_CHARACTERISTICS_GAMMA22,
    GAMMA28 = C.SDL_TRANSFER_CHARACTERISTICS_GAMMA28,
    BT601 = C.SDL_TRANSFER_CHARACTERISTICS_BT601,
    SMPTE240 = C.SDL_TRANSFER_CHARACTERISTICS_SMPTE240,
    LINEAR = C.SDL_TRANSFER_CHARACTERISTICS_LINEAR,
    LOG100 = C.SDL_TRANSFER_CHARACTERISTICS_LOG100,
    LOG100_SQRT10 = C.SDL_TRANSFER_CHARACTERISTICS_LOG100_SQRT10,
    IEC61966 = C.SDL_TRANSFER_CHARACTERISTICS_IEC61966,
    BT1361 = C.SDL_TRANSFER_CHARACTERISTICS_BT1361,
    SRGB = C.SDL_TRANSFER_CHARACTERISTICS_SRGB,
    BT2020_10BIT = C.SDL_TRANSFER_CHARACTERISTICS_BT2020_10BIT,
    BT2020_12BIT = C.SDL_TRANSFER_CHARACTERISTICS_BT2020_12BIT,
    PQ = C.SDL_TRANSFER_CHARACTERISTICS_PQ,
    SMPTE428 = C.SDL_TRANSFER_CHARACTERISTICS_SMPTE428,
    HLG = C.SDL_TRANSFER_CHARACTERISTICS_HLG,
    CUSTOM = C.SDL_TRANSFER_CHARACTERISTICS_CUSTOM,

    pub const to_c = c_enum_conversions(TransferCharacteristics, C.SDL_TransferCharacteristics).to_c;
    pub const from_c = c_enum_conversions(TransferCharacteristics, C.SDL_TransferCharacteristics).from_c;
};

pub const MatrixCoefficients = enum(C.SDL_MatrixCoefficients) {
    IDENTITY = C.SDL_MATRIX_COEFFICIENTS_IDENTITY,
    BT709 = C.SDL_MATRIX_COEFFICIENTS_BT709,
    UNSPECIFIED = C.SDL_MATRIX_COEFFICIENTS_UNSPECIFIED,
    FCC = C.SDL_MATRIX_COEFFICIENTS_FCC,
    BT470BG = C.SDL_MATRIX_COEFFICIENTS_BT470BG,
    BT601 = C.SDL_MATRIX_COEFFICIENTS_BT601,
    SMPTE240 = C.SDL_MATRIX_COEFFICIENTS_SMPTE240,
    YCGCO = C.SDL_MATRIX_COEFFICIENTS_YCGCO,
    BT2020_NCL = C.SDL_MATRIX_COEFFICIENTS_BT2020_NCL,
    BT2020_CL = C.SDL_MATRIX_COEFFICIENTS_BT2020_CL,
    SMPTE2085 = C.SDL_MATRIX_COEFFICIENTS_SMPTE2085,
    CHROMA_DERIVED_NCL = C.SDL_MATRIX_COEFFICIENTS_CHROMA_DERIVED_NCL,
    CHROMA_DERIVED_CL = C.SDL_MATRIX_COEFFICIENTS_CHROMA_DERIVED_CL,
    ICTCP = C.SDL_MATRIX_COEFFICIENTS_ICTCP,
    CUSTOM = C.SDL_MATRIX_COEFFICIENTS_CUSTOM,

    pub const to_c = c_enum_conversions(MatrixCoefficients, C.SDL_MatrixCoefficients).to_c;
    pub const from_c = c_enum_conversions(MatrixCoefficients, C.SDL_MatrixCoefficients).from_c;
};

pub const ChromaLocation = enum(C.SDL_ChromaLocation) {
    NONE = C.SDL_CHROMA_LOCATION_NONE,
    LEFT = C.SDL_CHROMA_LOCATION_LEFT,
    CENTER = C.SDL_CHROMA_LOCATION_CENTER,
    TOPLEFT = C.SDL_CHROMA_LOCATION_TOPLEFT,

    pub const to_c = c_enum_conversions(ChromaLocation, C.SDL_ChromaLocation).to_c;
    pub const from_c = c_enum_conversions(ChromaLocation, C.SDL_ChromaLocation).from_c;
};

pub const PixelFormatDetails = extern struct {
    format: PixelFormat = .UNKNOWN,
    bits_per_pixel: u8 = 0,
    bytes_per_pixel: u8 = 0,
    padding: [2]u8 = @splat(0),
    Rmask: u32 = 0,
    Gmask: u32 = 0,
    Bmask: u32 = 0,
    Amask: u32 = 0,
    Rbits: u8 = 0,
    Gbits: u8 = 0,
    Bbits: u8 = 0,
    Abits: u8 = 0,
    Rshift: u8 = 0,
    Gshift: u8 = 0,
    Bshift: u8 = 0,
    Ashift: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(PixelFormatDetails, C.SDL_PixelFormatDetails).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PixelFormatDetails, C.SDL_PixelFormatDetails).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PixelFormatDetails, C.SDL_PixelFormatDetails).to_c;
    pub const from_c = c_non_opaque_conversions(PixelFormatDetails, C.SDL_PixelFormatDetails).from_c;

    pub fn map_rgb(self: *const PixelFormatDetails, palette: ?*const ColorPalette, red: u8, green: u8, blue: u8) u32 {
        const palette_ptr: ?*const C.SDL_Palette = if (palette) |p| p.to_c_ptr_const() else null;
        return C.SDL_MapRGB(@ptrCast(self), palette_ptr, red, green, blue);
    }
    pub fn map_rgba(self: *const PixelFormatDetails, palette: ?*const ColorPalette, red: u8, green: u8, blue: u8, alpha: u8) u32 {
        const palette_ptr: ?*const C.SDL_Palette = if (palette) |p| p.to_c_ptr_const() else null;
        return C.SDL_MapRGBA(@ptrCast(self), palette_ptr, red, green, blue, alpha);
    }
    pub fn get_rgb(self: *const PixelFormatDetails, pixel: u32, palette: ?*const ColorPalette) ColorRGB {
        var red: u8 = 0;
        var green: u8 = 0;
        var blue: u8 = 0;
        const palette_ptr: ?*const C.SDL_Palette = if (palette) |p| p.to_c_ptr_const() else null;
        C.SDL_GetRGB(pixel, @ptrCast(self), palette_ptr, &red, &green, &blue);
        return ColorRGB.new(.{ .R = red, .G = green, .B = blue });
    }
    pub fn get_rgba(self: *const PixelFormatDetails, pixel: u32, palette: ?*const ColorPalette) Color {
        var red: u8 = 0;
        var green: u8 = 0;
        var blue: u8 = 0;
        var alpha: u8 = 0;
        const palette_ptr: ?*const C.SDL_Palette = if (palette) |p| p.to_c_ptr_const() else null;
        C.SDL_GetRGBA(pixel, @ptrCast(self), palette_ptr, &red, &green, &blue, &alpha);
        return Color.new(.{ .R = red, .G = green, .B = blue, .A = alpha });
    }
};

pub const AudioSpec = extern struct {
    format: AudioFormat = .UNKNOWN,
    channels: c_int = 0,
    freq: c_int = 0,

    pub const to_c_ptr = c_non_opaque_conversions(AudioSpec, C.SDL_AudioSpec).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AudioSpec, C.SDL_AudioSpec).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AudioSpec, C.SDL_AudioSpec).to_c;
    pub const from_c = c_non_opaque_conversions(AudioSpec, C.SDL_AudioSpec).from_c;

    pub fn frame_size(self: *AudioSpec) c_int {
        return @as(c_int, @intCast(self.format.byte_size())) * self.channels;
    }
};

pub const AudioPostmixCallback = fn (userdata: ?*anyopaque, aduio_spec: ?*C.SDL_AudioSpec, samples_ptr: ?[*]f32, samples_len: c_int) callconv(.c) void;

pub const AudioDeviceID = extern struct {
    id: u32 = 0,

    pub const DEFAULT_PLAYBACK_DEVICE = AudioDeviceID{ .id = C.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK };
    pub const DEFAULT_RECORDING_DEVICE = AudioDeviceID{ .id = C.SDL_AUDIO_DEVICE_DEFAULT_RECORDING };
    pub inline fn default_playback_device() AudioDeviceID {
        return DEFAULT_PLAYBACK_DEVICE;
    }
    pub inline fn default_recording_device() AudioDeviceID {
        return DEFAULT_RECORDING_DEVICE;
    }

    pub fn is_null(self: AudioDeviceID) bool {
        return self.id == 0;
    }
    pub fn get_all_playback_devices() Error!AudioDeviceIDList {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]AudioDeviceID, C.SDL_GetAudioPlaybackDevices(&len));
        return AudioDeviceIDList{ .list = ptr[0..@intCast(len)] };
    }
    pub fn get_all_recording_devices() Error!AudioDeviceIDList {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]AudioDeviceID, C.SDL_GetAudioRecordingDevices(&len));
        return AudioDeviceIDList{ .list = ptr[0..@intCast(len)] };
    }
    pub fn get_name(self: AudioDeviceID) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetAudioDeviceName(self.id));
    }
    pub fn get_format(self: AudioDeviceID) Error!AudioDeviceFormat {
        var fmt: AudioDeviceFormat = undefined;
        try ok_or_fail_err(C.SDL_GetAudioDeviceFormat(self.id, @ptrCast(@alignCast(&fmt.spec)), &fmt.sample_frames_len));
        return fmt;
    }
    pub fn get_channel_map(self: AudioDeviceID) Error!AudioChannelMap {
        var len: c_int = 0;
        // VERIFY: this was declared as returning AudioDeviceFormat while
        // constructing an AudioChannelMap.
        const ptr = try ptr_cast_or_null_err([*]c_int, C.SDL_GetAudioDeviceChannelMap(self.id, &len));
        return AudioChannelMap{
            .map = ptr[0..@intCast(len)],
        };
    }
    pub fn open_device(self: AudioDeviceID, spec_request: AudioSpecRequest) Error!AudioDeviceID {
        return AudioDeviceID{ .id = try nonzero_or_null_err(C.SDL_OpenAudioDevice(self.id, @ptrCast(@alignCast(spec_request.spec_ptr)))) };
    }
    pub fn is_physical(self: AudioDeviceID) bool {
        return C.SDL_IsAudioDevicePhysical(self.id);
    }
    pub fn is_playback_device(self: AudioDeviceID) bool {
        return C.SDL_IsAudioDevicePlayback(self.id);
    }
    pub fn is_recording_device(self: AudioDeviceID) bool {
        return !C.SDL_IsAudioDevicePlayback(self.id);
    }
    pub fn pause_operation(self: AudioDeviceID) Error!void {
        return ok_or_fail_err(C.SDL_PauseAudioDevice(self.id));
    }
    pub fn resume_operation(self: AudioDeviceID) Error!void {
        return ok_or_fail_err(C.SDL_ResumeAudioDevice(self.id));
    }
    pub fn is_paused(self: AudioDeviceID) bool {
        return C.SDL_AudioDevicePaused(self.id);
    }
    pub fn get_gain(self: AudioDeviceID) f32 {
        return C.SDL_GetAudioDeviceGain(self.id);
    }
    pub fn set_gain(self: AudioDeviceID, gain: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioDeviceGain(self.id, gain));
    }
    pub fn close(self: AudioDeviceID) void {
        C.SDL_CloseAudioDevice(self.id);
    }
    pub fn bind_audio_stream(self: AudioDeviceID, audio_stream: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_BindAudioStream(self.id, audio_stream.to_c()));
    }
    pub fn bind_many_audio_streams(self: AudioDeviceID, audio_streams: []*AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_BindAudioStreams(self.id, @ptrCast(@alignCast(audio_streams.ptr)), @intCast(audio_streams.len)));
    }
    pub fn open_new_audio_stream(self: AudioDeviceID, spec: AudioSpec, callback: ?*AudioStreamCallback, userdata: ?*anyopaque) Error!*AudioStream {
        // VERIFY: the C function takes a const AudioSpec pointer.
        return ptr_cast_or_fail_err(*AudioStream, C.SDL_OpenAudioDeviceStream(self.id, @ptrCast(@alignCast(&spec)), @ptrCast(@alignCast(callback)), userdata));
    }
    pub fn set_postmix_callback(self: AudioDeviceID, postmix_callback: *const AudioPostmixCallback, userdata: ?*anyopaque) Error!void {
        // VERIFY(rule 4.3): function-pointer ABI cast.
        return ok_or_fail_err(C.SDL_SetAudioPostmixCallback(self.id, @ptrCast(postmix_callback), userdata));
    }
};

/// Helper struct for SDL functions that require a `?*AudioSpec` where:
/// - `null` == use default for device
/// - `*AudioSpec` == use specific spec
pub const AudioSpecRequest = extern struct {
    spec_ptr: ?*AudioSpec,

    pub fn use_default() AudioSpecRequest {
        return AudioSpecRequest{ .spec_ptr = null };
    }
    pub fn spec(spec_: *AudioSpec) AudioSpecRequest {
        return AudioSpecRequest{ .spec_ptr = spec_ };
    }
};

pub const AudioDeviceFormat = extern struct {
    spec: AudioSpec,
    sample_frames_len: c_int,
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const AudioChannelMap = struct {
    map: []c_int,

    pub fn free(self: *AudioChannelMap) void {
        Mem.free(@ptrCast(self.map.ptr));
    }
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const AudioDeviceIDList = struct {
    list: []AudioDeviceID,

    pub fn free(self: AudioDeviceIDList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

pub const AudioStream = opaque {
    fn to_c(self: *AudioStream) *C.SDL_AudioStream {
        return @ptrCast(@alignCast(self));
    }
    pub fn unbind_streams(streams: []*AudioStream) void {
        C.SDL_UnbindAudioStreams(@ptrCast(@alignCast(streams.ptr)), @intCast(streams.len));
    }
    pub fn unbind(self: *AudioStream) void {
        C.SDL_UnbindAudioStream(self.to_c());
    }
    pub fn get_device(self: *AudioStream) Error!AudioDeviceID {
        return AudioDeviceID{ .id = try nonzero_or_null_err(C.SDL_GetAudioStreamDevice(self.to_c())) };
    }
    pub fn create(format: AudioStreamFormat) Error!*AudioStream {
        return ptr_cast_or_fail_err(*AudioStream, C.SDL_CreateAudioStream(@ptrCast(@alignCast(format.input_spec)), @ptrCast(@alignCast(format.output_spec))));
    }
    pub fn get_properties(self: *AudioStream) Error!PropertiesID {
        return PropertiesID{ .id = try nonzero_or_null_err(C.SDL_GetAudioStreamProperties(self.to_c())) };
    }
    pub fn get_format(self: *AudioStream) Error!AudioStreamFormat {
        var fmt: AudioStreamFormat = undefined;
        try ok_or_fail_err(C.SDL_GetAudioStreamFormat(self.to_c(), @ptrCast(@alignCast(&fmt.input_spec)), @ptrCast(@alignCast(&fmt.output_spec))));
        return fmt;
    }
    pub fn set_format(self: *AudioStream, format: AudioStreamFormat) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamFormat(self.to_c(), @ptrCast(@alignCast(format.input_spec)), @ptrCast(@alignCast(format.output_spec))));
    }
    pub fn get_frequency_ratio(self: *AudioStream) f32 {
        return C.SDL_GetAudioStreamFrequencyRatio(self.to_c());
    }
    pub fn set_frequency_ratio(self: *AudioStream, freq_ratio: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamFrequencyRatio(self.to_c(), freq_ratio));
    }
    pub fn get_gain(self: *AudioStream) f32 {
        return C.SDL_GetAudioStreamGain(self.to_c());
    }
    pub fn set_gain(self: *AudioStream, gain: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamGain(self.to_c(), gain));
    }
    pub fn get_input_channel_map(self: *AudioStream) Error!AudioChannelMap {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]c_int, C.SDL_GetAudioStreamInputChannelMap(self.to_c(), &len));
        return AudioChannelMap{ .map = ptr[0..@intCast(len)] };
    }
    pub fn get_output_channel_map(self: *AudioStream) Error!AudioChannelMap {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]c_int, C.SDL_GetAudioStreamOutputChannelMap(self.to_c(), &len));
        return AudioChannelMap{ .map = ptr[0..@intCast(len)] };
    }
    pub fn set_input_channel_map(self: *AudioStream, channel_map: AudioChannelMap) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamInputChannelMap(self.to_c(), channel_map.map.ptr, @intCast(channel_map.map.len)));
    }
    pub fn set_output_channel_map(self: *AudioStream, channel_map: AudioChannelMap) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamOutputChannelMap(self.to_c(), channel_map.map.ptr, @intCast(channel_map.map.len)));
    }
    pub fn put_in_audio_data(self: *AudioStream, data: []const u8) Error!void {
        return ok_or_fail_err(C.SDL_PutAudioStreamData(self.to_c(), data.ptr, @intCast(data.len)));
    }
    pub fn take_out_audio_data(self: *AudioStream, dst_buffer: []u8) Error!void {
        // VERIFY: this called SDL_PutAudioStreamData instead of
        // SDL_GetAudioStreamData, writing from the destination buffer back into
        // the stream.
        _ = try greater_than_or_equal_to_zero_or_fail_err(C.SDL_GetAudioStreamData(self.to_c(), dst_buffer.ptr, @intCast(dst_buffer.len)));
    }
    pub fn get_bytes_available_to_take_out(self: *AudioStream) Error!c_int {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_GetAudioStreamAvailable(self.to_c()));
    }
    pub fn get_bytes_queued_for_take_out(self: *AudioStream) Error!c_int {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_GetAudioStreamQueued(self.to_c()));
    }
    pub fn flush(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_FlushAudioStream(self.to_c()));
    }
    pub fn clear(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_ClearAudioStream(self.to_c()));
    }
    pub fn pause_device(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_PauseAudioStreamDevice(self.to_c()));
    }
    pub fn resume_device(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_ResumeAudioStreamDevice(self.to_c()));
    }
    pub fn is_device_paused(self: *AudioStream) bool {
        return C.SDL_AudioStreamDevicePaused(self.to_c());
    }
    pub fn lock(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_LockAudioStream(self.to_c()));
    }
    pub fn unlock(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_UnlockAudioStream(self.to_c()));
    }
    pub fn set_take_out_callback(self: *AudioStream, callback: *AudioStreamCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamGetCallback(self.to_c(), @ptrCast(@alignCast(callback)), userdata));
    }
    pub fn clear_take_out_callback(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamGetCallback(self.to_c(), null, null));
    }
    pub fn set_put_in_callback(self: *AudioStream, callback: *AudioStreamCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamPutCallback(self.to_c(), @ptrCast(@alignCast(callback)), userdata));
    }
    pub fn clear_put_in_callback(self: *AudioStream) Error!void {
        return ok_or_fail_err(C.SDL_SetAudioStreamPutCallback(self.to_c(), null, null));
    }
    pub fn destroy(self: *AudioStream) void {
        C.SDL_DestroyAudioStream(self.to_c());
    }

    pub fn put_data_no_copy(stream: *AudioStream, data: []const u8, callback: ?*const AudioStreamDataCompleteCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_PutAudioStreamDataNoCopy(stream.to_c(), data.ptr, @intCast(data.len), @ptrCast(callback), userdata));
    }
    pub fn put_planar_data(stream: *AudioStream, channels: []const []const u8, samples_per_channel: c_int) Error!void {
        var pointers: [32]?*const anyopaque = undefined;
        if (channels.len > pointers.len) return Error.SDL_invalid_value;
        for (channels, 0..) |channel, index| pointers[index] = channel.ptr;
        return ok_or_fail_err(C.SDL_PutAudioStreamPlanarData(stream.to_c(), @ptrCast(&pointers), @intCast(channels.len), samples_per_channel));
    }
};

pub const AudioStreamCallback = fn (userdata: ?*anyopaque, stream: *AudioStream, additional_needed: c_int, total_available: c_int) callconv(.c) void;

/// Helper struct for SDL functions that expect an input `*AudioSpec` and
/// _optional_ output `?*AudioSpec` where for the output spec:
/// - `null` == same as input
/// - `*AudioSpec` == convert from the input spec to the output spec
pub const AudioStreamFormat = extern struct {
    input_spec: *AudioSpec,
    output_spec: ?*AudioSpec,

    pub inline fn same_input_and_output(spec: *AudioSpec) AudioStreamFormat {
        return AudioStreamFormat{
            .input_spec = spec,
            .output_spec = null,
        };
    }

    pub inline fn convert_input_to_output(input: *AudioSpec, output: *AudioSpec) AudioStreamFormat {
        return AudioStreamFormat{
            .input_spec = input,
            .output_spec = output,
        };
    }
};

pub const GamepadType = enum(C.SDL_GamepadType) {
    UNKNOWN = C.SDL_GAMEPAD_TYPE_UNKNOWN,
    STANDARD = C.SDL_GAMEPAD_TYPE_STANDARD,
    XBOX360 = C.SDL_GAMEPAD_TYPE_XBOX360,
    XBOXONE = C.SDL_GAMEPAD_TYPE_XBOXONE,
    PS3 = C.SDL_GAMEPAD_TYPE_PS3,
    PS4 = C.SDL_GAMEPAD_TYPE_PS4,
    PS5 = C.SDL_GAMEPAD_TYPE_PS5,
    NINTENDO_SWITCH_PRO = C.SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO,
    NINTENDO_SWITCH_JOYCON_LEFT = C.SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_LEFT,
    NINTENDO_SWITCH_JOYCON_RIGHT = C.SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_RIGHT,
    NINTENDO_SWITCH_JOYCON_PAIR = C.SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR,

    pub const COUNT: C.SDL_GamepadType = C.SDL_GAMEPAD_TYPE_COUNT;

    pub const to_c = c_enum_conversions(GamepadType, C.SDL_GamepadType).to_c;
    pub const from_c = c_enum_conversions(GamepadType, C.SDL_GamepadType).from_c;

    pub fn from_string(str: [*:0]const u8) GamepadType {
        return GamepadType.from_c(C.SDL_GetGamepadTypeFromString(str));
    }
    pub fn to_string(self: GamepadType) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadStringForType(self.to_c()));
    }

    pub fn get_label_for_face_button(self: GamepadType, button: GamepadButton) GamepadFaceButtonLabel {
        return GamepadFaceButtonLabel.from_c(C.SDL_GetGamepadButtonLabelForType(self.to_c(), button.to_c()));
    }
};

pub const GamepadButton = enum(u8) {
    SOUTH = C.SDL_GAMEPAD_BUTTON_SOUTH,
    EAST = C.SDL_GAMEPAD_BUTTON_EAST,
    WEST = C.SDL_GAMEPAD_BUTTON_WEST,
    NORTH = C.SDL_GAMEPAD_BUTTON_NORTH,
    BACK = C.SDL_GAMEPAD_BUTTON_BACK,
    GuidE = C.SDL_GAMEPAD_BUTTON_GUIDE,
    START = C.SDL_GAMEPAD_BUTTON_START,
    LEFT_STICK = C.SDL_GAMEPAD_BUTTON_LEFT_STICK,
    RIGHT_STICK = C.SDL_GAMEPAD_BUTTON_RIGHT_STICK,
    LEFT_SHOULDER = C.SDL_GAMEPAD_BUTTON_LEFT_SHOULDER,
    RIGHT_SHOULDER = C.SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER,
    DPAD_UP = C.SDL_GAMEPAD_BUTTON_DPAD_UP,
    DPAD_DOWN = C.SDL_GAMEPAD_BUTTON_DPAD_DOWN,
    DPAD_LEFT = C.SDL_GAMEPAD_BUTTON_DPAD_LEFT,
    DPAD_RIGHT = C.SDL_GAMEPAD_BUTTON_DPAD_RIGHT,
    MISC1 = C.SDL_GAMEPAD_BUTTON_MISC1,
    RIGHT_PADDLE1 = C.SDL_GAMEPAD_BUTTON_RIGHT_PADDLE1,
    LEFT_PADDLE1 = C.SDL_GAMEPAD_BUTTON_LEFT_PADDLE1,
    RIGHT_PADDLE2 = C.SDL_GAMEPAD_BUTTON_RIGHT_PADDLE2,
    LEFT_PADDLE2 = C.SDL_GAMEPAD_BUTTON_LEFT_PADDLE2,
    TOUCHPAD = C.SDL_GAMEPAD_BUTTON_TOUCHPAD,
    MISC2 = C.SDL_GAMEPAD_BUTTON_MISC2,
    MISC3 = C.SDL_GAMEPAD_BUTTON_MISC3,
    MISC4 = C.SDL_GAMEPAD_BUTTON_MISC4,
    MISC5 = C.SDL_GAMEPAD_BUTTON_MISC5,
    MISC6 = C.SDL_GAMEPAD_BUTTON_MISC6,
    _,

    pub const COUNT: u8 = C.SDL_GAMEPAD_BUTTON_COUNT;

    pub inline fn from_int(val: anytype) GamepadButton {
        return @fromBackingInt(@intCast(@as(u8, @intCast(val))));
    }

    pub const to_c = c_enum_conversions(GamepadButton, u8).to_c;
    pub const from_c = c_enum_conversions(GamepadButton, u8).from_c;

    pub fn from_string(str: [*:0]const u8) GamepadButton {
        return GamepadButton.from_c(@intCast(C.SDL_GetGamepadButtonFromString(str)));
    }
    pub fn to_string(self: GamepadButton) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadStringForButton(self.to_c()));
    }
};

pub const GamepadFaceButtonLabel = enum(c_uint) {
    UNKNOWN = C.SDL_GAMEPAD_BUTTON_LABEL_UNKNOWN,
    A = C.SDL_GAMEPAD_BUTTON_LABEL_A,
    B = C.SDL_GAMEPAD_BUTTON_LABEL_B,
    X = C.SDL_GAMEPAD_BUTTON_LABEL_X,
    Y = C.SDL_GAMEPAD_BUTTON_LABEL_Y,
    CROSS = C.SDL_GAMEPAD_BUTTON_LABEL_CROSS,
    CIRCLE = C.SDL_GAMEPAD_BUTTON_LABEL_CIRCLE,
    SQUARE = C.SDL_GAMEPAD_BUTTON_LABEL_SQUARE,
    TRIANGLE = C.SDL_GAMEPAD_BUTTON_LABEL_TRIANGLE,

    pub const to_c = c_enum_conversions(GamepadFaceButtonLabel, c_uint).to_c;
    pub const from_c = c_enum_conversions(GamepadFaceButtonLabel, c_uint).from_c;
};

pub const GamepadAxis = enum(u8) {
    LEFTX = C.SDL_GAMEPAD_AXIS_LEFTX,
    LEFTY = C.SDL_GAMEPAD_AXIS_LEFTY,
    RIGHTX = C.SDL_GAMEPAD_AXIS_RIGHTX,
    RIGHTY = C.SDL_GAMEPAD_AXIS_RIGHTY,
    LEFT_TRIGGER = C.SDL_GAMEPAD_AXIS_LEFT_TRIGGER,
    RIGHT_TRIGGER = C.SDL_GAMEPAD_AXIS_RIGHT_TRIGGER,

    pub const COUNT: u8 = C.SDL_GAMEPAD_AXIS_COUNT;

    pub const to_c = c_enum_conversions(GamepadAxis, u8).to_c;
    pub const from_c = c_enum_conversions(GamepadAxis, u8).from_c;

    pub fn from_string(str: [*:0]const u8) GamepadAxis {
        return GamepadAxis.from_c(@intCast(C.SDL_GetGamepadAxisFromString(str)));
    }
    pub fn to_string(self: GamepadAxis) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadStringForAxis(self.to_c()));
    }
};

pub const GamepadBindingType = enum(c_uint) {
    NONE = C.SDL_GAMEPAD_BINDTYPE_NONE,
    BUTTON = C.SDL_GAMEPAD_BINDTYPE_BUTTON,
    AXIS = C.SDL_GAMEPAD_BINDTYPE_AXIS,
    HAT = C.SDL_GAMEPAD_BINDTYPE_HAT,

    pub const to_c = c_enum_conversions(GamepadBindingType, c_uint).to_c;
    pub const from_c = c_enum_conversions(GamepadBindingType, c_uint).from_c;
};

pub const StorageInterface = extern struct {
    version: C.Uint32 = @sizeOf(*StorageInterface),
    close: ?*const fn (?*anyopaque) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque) callconv(.c) bool),
    ready: ?*const fn (?*anyopaque) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque) callconv(.c) bool),
    enumerate: ?*const fn (?*anyopaque, [*c]const u8, C.SDL_EnumerateDirectoryCallback, ?*anyopaque) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, C.SDL_EnumerateDirectoryCallback, ?*anyopaque) callconv(.c) bool),
    info: ?*const fn (?*anyopaque, [*c]const u8, [*c]C.SDL_PathInfo) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, [*c]C.SDL_PathInfo) callconv(.c) bool),
    read_file: ?*const fn (?*anyopaque, [*c]const u8, ?*anyopaque, C.Uint64) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, ?*anyopaque, C.Uint64) callconv(.c) bool),
    write_file: ?*const fn (?*anyopaque, [*c]const u8, ?*const anyopaque, C.Uint64) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, ?*const anyopaque, C.Uint64) callconv(.c) bool),
    mkdir: ?*const fn (?*anyopaque, [*c]const u8) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8) callconv(.c) bool),
    remove: ?*const fn (?*anyopaque, [*c]const u8) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8) callconv(.c) bool),
    rename: ?*const fn (?*anyopaque, [*c]const u8, [*c]const u8) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, [*c]const u8) callconv(.c) bool),
    copy: ?*const fn (?*anyopaque, [*c]const u8, [*c]const u8) callconv(.c) bool = @import("std").mem.zeroes(?*const fn (?*anyopaque, [*c]const u8, [*c]const u8) callconv(.c) bool),
    space_remaining: ?*const fn (?*anyopaque) callconv(.c) C.Uint64 = @import("std").mem.zeroes(?*const fn (?*anyopaque) callconv(.c) C.Uint64),
};

pub const Storage = opaque {
    pub const to_c_ptr = c_opaque_conversions(Storage, C.SDL_Storage).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Storage, C.SDL_Storage).from_c_ptr;
    pub fn open_app_readonly_storage_folder(override: [:0]const u8, properties: PropertiesID) Error!*Storage {
        return ptr_cast_or_fail_err(*Storage, C.SDL_OpenTitleStorage(override.ptr, properties.id));
    }
    pub fn open_user_storage_folder(org_name: [:0]const u8, app_name: [:0]const u8, properties: PropertiesID) Error!*Storage {
        return ptr_cast_or_fail_err(*Storage, C.SDL_OpenUserStorage(org_name.ptr, app_name.ptr, properties.id));
    }
    pub fn open_filesystem(path: [:0]const u8) Error!*Storage {
        return ptr_cast_or_fail_err(*Storage, C.SDL_OpenFileStorage(path.ptr));
    }
    pub fn open_storage_with_custom_interface(iface: StorageInterface, userdata: ?*anyopaque) Error!*Storage {
        return ptr_cast_or_fail_err(*Storage, C.SDL_OpenStorage(@ptrCast(@alignCast(&iface)), userdata));
    }
    pub fn close(self: *Storage) Error!void {
        return ok_or_fail_err(C.SDL_CloseStorage(self.to_c_ptr()));
    }
    pub fn is_ready(self: *Storage) bool {
        return C.SDL_StorageReady(self.to_c_ptr());
    }
    pub fn get_file_size(self: *Storage, sub_path: [:0]const u8) Error!u64 {
        var size: u64 = 0;
        try ok_or_null_err(C.SDL_GetStorageFileSize(self.to_c_ptr(), sub_path.ptr, &size));
        return size;
    }
    pub fn read_file_into_buffer(self: *Storage, sub_path: [:0]const u8, buffer: []u8) Error!void {
        try ok_or_fail_err(C.SDL_ReadStorageFile(self.to_c_ptr(), sub_path.ptr, buffer.ptr, @intCast(buffer.len)));
    }
    pub fn write_file_from_buffer(self: *Storage, sub_path: [:0]const u8, buffer: []const u8) Error!void {
        try ok_or_fail_err(C.SDL_WriteStorageFile(self.to_c_ptr(), sub_path.ptr, buffer.ptr, @intCast(buffer.len)));
    }
    pub fn create_directory(self: *Storage, sub_path: [:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_CreateStorageDirectory(self.to_c_ptr(), sub_path.ptr));
    }
    pub fn do_callback_for_each_directory_entry(self: *Storage, sub_path: [:0]const u8, callback: *const FolderEntryCallback, callback_data: ?*anyopaque) Error!void {
        try ok_or_fail_err(C.SDL_EnumerateStorageDirectory(self.to_c_ptr(), sub_path.ptr, @ptrCast(@alignCast(callback)), callback_data));
    }
    pub fn delete_file_or_empty_directory(self: *Storage, sub_path: [:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_RemoveStoragePath(self.to_c_ptr(), sub_path.ptr));
    }
    // VERIFY(rule 5): Storage is opaque and cannot be passed by value.
    pub fn rename_file_or_directory(self: *Storage, old_sub_path: [:0]const u8, new_sub_path: [:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_RenameStoragePath(self.to_c_ptr(), old_sub_path.ptr, new_sub_path.ptr));
    }
    pub fn copy_file(self: *Storage, old_sub_path: [:0]const u8, new_sub_path: [:0]const u8) Error!void {
        try ok_or_fail_err(C.SDL_CopyStorageFile(self.to_c_ptr(), old_sub_path.ptr, new_sub_path.ptr));
    }
    pub fn get_path_info(self: *Storage, sub_path: [:0]const u8) Error!PathInfo {
        var info = PathInfo{};
        try ok_or_null_err(C.SDL_GetStoragePathInfo(self.to_c_ptr(), sub_path.ptr, @ptrCast(@alignCast(&info))));
        return info;
    }
    pub fn get_remaining_storage_space(self: *Storage) u64 {
        return @intCast(C.SDL_GetStorageSpaceRemaining(self.to_c_ptr()));
    }
    pub fn get_directory_glob(self: *Storage, sub_path: [:0]const u8, pattern: [:0]const u8, case_insensitive: bool) Error!DirectoryGlob {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]const [*:0]const u8, C.SDL_GlobStorageDirectory(self.to_c_ptr(), sub_path.ptr, pattern.ptr, @intCast(@intFromBool(case_insensitive)), &len));
        return DirectoryGlob{
            .strings = ptr[0..@intCast(len)],
        };
    }
};

pub const FolderEntryCallback = fn (callback_data: ?*anyopaque, folder_name: [*:0]const u8, entry_name: [*:0]const u8) callconv(.c) EnumerationResult;

pub const EnumerationResult = enum(C.SDL_EnumerationResult) {
    CONTINUE = C.SDL_ENUM_CONTINUE,
    SUCCESS = C.SDL_ENUM_SUCCESS,
    FAILURE = C.SDL_ENUM_FAILURE,

    pub const to_c = c_enum_conversions(EnumerationResult, C.SDL_EnumerationResult).to_c;
    pub const from_c = c_enum_conversions(EnumerationResult, C.SDL_EnumerationResult).from_c;
};

pub const PathInfo = extern struct {
    path_type: PathType = .NONE,
    size: u64 = 0,
    create_time: Nanoseconds = Nanoseconds{},
    modify_time: Nanoseconds = Nanoseconds{},
    access_time: Nanoseconds = Nanoseconds{},

    pub const to_c_ptr = c_non_opaque_conversions(PathInfo, C.SDL_PathInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PathInfo, C.SDL_PathInfo).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PathInfo, C.SDL_PathInfo).to_c;
    pub const from_c = c_non_opaque_conversions(PathInfo, C.SDL_PathInfo).from_c;
};

pub const PathType = enum(C.SDL_PathType) {
    NONE = C.SDL_PATHTYPE_NONE,
    FILE = C.SDL_PATHTYPE_FILE,
    DIRECTORY = C.SDL_PATHTYPE_DIRECTORY,
    OTHER = C.SDL_PATHTYPE_OTHER,

    pub const to_c = c_enum_conversions(PathType, C.SDL_PathType).to_c;
    pub const from_c = c_enum_conversions(PathType, C.SDL_PathType).from_c;
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const DirectoryGlob = struct {
    strings: []const [*:0]const u8,

    pub fn get_string(self: DirectoryGlob, index: usize) []const u8 {
        assert(index < self.strings.len);
        // VERIFY: the referenced Utils helper no longer exists.
        return std.mem.span(self.strings[index]);
    }

    pub fn free(self: DirectoryGlob) void {
        Mem.free(@ptrCast(@constCast(self.strings.ptr)));
    }
};

pub const KeyboardID = extern struct {
    id: u32 = 0,

    pub fn get_name(self: KeyboardID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetKeyboardNameForID(self.id));
    }
};

pub const Camera = opaque {
    pub const to_c_ptr = c_opaque_conversions(Camera, C.SDL_Camera).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Camera, C.SDL_Camera).from_c_ptr;
    pub fn get_permission_state(self: *Camera) CameraPermissionState {
        return CameraPermissionState.from_c(C.SDL_GetCameraPermissionState(self.to_c_ptr()));
    }
    pub fn get_id(self: *Camera) CameraID {
        return .{ .id = C.SDL_GetCameraID(self.to_c_ptr()) };
    }
    pub fn get_properties(self: *Camera) PropertiesID {
        return .{ .id = C.SDL_GetCameraProperties(self.to_c_ptr()) };
    }
    pub fn get_format(self: *Camera) Error!CameraSpec {
        var spec = CameraSpec{};
        try ok_or_fail_err(C.SDL_GetCameraFormat(self.to_c_ptr(), spec.to_c_ptr()));
        return spec;
    }
    pub fn acquire_frame(self: *Camera, timestamp_ns: *u64) Error!*Surface {
        return ptr_cast_or_fail_err(*Surface, C.SDL_AcquireCameraFrame(self.to_c_ptr(), timestamp_ns));
    }
    pub fn release_frame(self: *Camera, frame: *Surface) void {
        C.SDL_ReleaseCameraFrame(self.to_c_ptr(), frame.to_c_ptr());
    }
    pub fn close(self: *Camera) void {
        C.SDL_CloseCamera(self.to_c_ptr());
    }
};

pub const CameraSpecList = struct {
    list: [*]?*const CameraSpec,
    len: usize,

    pub fn slice(self: CameraSpecList) []const ?*const CameraSpec {
        return self.list[0..self.len];
    }
    pub fn free(self: CameraSpecList) void {
        Mem.free(@ptrCast(self.list));
    }
};

pub const CameraSpec = extern struct {
    format: PixelFormat = .UNKNOWN,
    colorspace: Colorspace = .UNKNOWN,
    width: c_int = 0,
    height: c_int = 0,
    framerate_numerator: c_int = 0,
    framerate_denominator: c_int = 0,

    pub const to_c_ptr = c_non_opaque_conversions(CameraSpec, C.SDL_CameraSpec).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(CameraSpec, C.SDL_CameraSpec).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(CameraSpec, C.SDL_CameraSpec).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(CameraSpec, C.SDL_CameraSpec).to_c;
    pub const from_c = c_non_opaque_conversions(CameraSpec, C.SDL_CameraSpec).from_c;
};

pub const CameraPermissionState = enum(c_int) {
    DENIED = C.SDL_CAMERA_PERMISSION_STATE_DENIED,
    PENDING = C.SDL_CAMERA_PERMISSION_STATE_PENDING,
    APPROVED = C.SDL_CAMERA_PERMISSION_STATE_APPROVED,

    pub const to_c = c_enum_conversions(CameraPermissionState, C.SDL_CameraPermissionState).to_c;
    pub const from_c = c_enum_conversions(CameraPermissionState, C.SDL_CameraPermissionState).from_c;
};

pub const CameraPosition = enum(c_uint) {
    UNKNOWN = C.SDL_CAMERA_POSITION_UNKNOWN,
    FRONT_FACING = C.SDL_CAMERA_POSITION_FRONT_FACING,
    BACK_FACING = C.SDL_CAMERA_POSITION_BACK_FACING,

    pub const to_c = c_enum_conversions(CameraPosition, C.SDL_CameraPosition).to_c;
    pub const from_c = c_enum_conversions(CameraPosition, C.SDL_CameraPosition).from_c;
};

pub const Event = extern union {
    type: EventType,
    common: CommonEvent,
    display: DisplayEvent,
    window: WindowEvent,
    keyboard_device: KeyboardDeviceEvent,
    keyboard: KeyboardEvent,
    text_edit: TextEditEvent,
    text_edit_candidate: TextEditCandidateEvent,
    text_input: TextInputEvent,
    mouse_device: MouseDeviceEvent,
    mouse_motion: MouseMotionEvent,
    mouse_button: MouseButtonEvent,
    mouse_wheel: MouseWheelEvent,
    joy_device: JoyDeviceEvent,
    joy_axis: JoyAxisEvent,
    joy_ball: JoyBallEvent,
    joy_hat: JoyHatEvent,
    joy_button: JoyButtonEvent,
    joy_battery: JoyBatteryEvent,
    gamepad_device: GamepadDeviceEvent,
    gamepad_axis: GamepadAxisEvent,
    gamepad_button: GamepadButtonEvent,
    gamepad_touchpad: GamepadTouchpadEvent,
    gamepad_sensor: GamepadSensorEvent,
    audio_device: AudioDeviceEvent,
    camera_device: CameraDeviceEvent,
    sensor: SensorEvent,
    quit: QuitEvent,
    user: UserEvent,
    touch_finger: TouchFingerEvent,
    pinch_finger: PinchFingerEvent,
    pen_proximity: PenProximityEvent,
    pen_touch: PenTouchEvent,
    pen_motion: PenMotionEvent,
    pen_button: PenButtonEvent,
    pen_axis: PenAxisEvent,
    render: RenderEvent,
    drop: DropEvent,
    clipboard: ClipboardEvent,
    _FORCE_SIZE: [128]u8,

    pub const to_c_ptr = c_non_opaque_conversions(Event, C.SDL_Event).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Event, C.SDL_Event).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(Event, C.SDL_Event).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Event, C.SDL_Event).to_c;
    pub const from_c = c_non_opaque_conversions(Event, C.SDL_Event).from_c;

    pub fn convert_coords_to_render_coords(self: *Event, renderer: *Renderer) Error!void {
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), self.to_c_ptr()));
    }

    pub fn pump() void {
        C.SDL_PumpEvents();
    }
    pub fn poll(self: *Event) bool {
        return C.SDL_PollEvent(self.to_c_ptr());
    }
    pub fn wait(self: *Event) Error!void {
        return ok_or_fail_err(C.SDL_WaitEvent(self.to_c_ptr()));
    }
    pub fn wait_timeout(self: *Event, timeout_ms: i32) bool {
        return C.SDL_WaitEventTimeout(self.to_c_ptr(), timeout_ms);
    }
    pub fn push(self: *const Event) Error!void {
        return ok_or_fail_err(C.SDL_PushEvent(@constCast(self.to_c_ptr_const())));
    }

    pub fn peep(events: []Event, action: EventAction, min_type: EventType, max_type: EventType) Error![]Event {
        if (events.len == 0) return events;
        const result = C.SDL_PeepEvents(@ptrCast(events.ptr), @intCast(events.len), action.to_c(), @backingInt(min_type), @backingInt(max_type));
        if (result < 0) return Error.SDL_operation_failure;
        return events[0..@intCast(result)];
    }
    pub fn has(event_type: EventType) bool {
        return C.SDL_HasEvent(@backingInt(event_type));
    }
    pub fn has_range(min_type: EventType, max_type: EventType) bool {
        return C.SDL_HasEvents(@backingInt(min_type), @backingInt(max_type));
    }
    pub fn flush(event_type: EventType) void {
        C.SDL_FlushEvent(@backingInt(event_type));
    }
    pub fn flush_range(min_type: EventType, max_type: EventType) void {
        C.SDL_FlushEvents(@backingInt(min_type), @backingInt(max_type));
    }
    pub fn set_filter(filter: ?*const EventFilter, userdata: ?*anyopaque) void {
        C.SDL_SetEventFilter(@ptrCast(filter), userdata);
    }
    pub fn get_filter(userdata: ?*?*anyopaque) Error!*const EventFilter {
        var filter: C.SDL_EventFilter = null;
        if (!C.SDL_GetEventFilter(&filter, @ptrCast(userdata))) return Error.SDL_null_value;
        return @ptrCast(filter);
    }
    pub fn add_watch(filter: *const EventFilter, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_AddEventWatch(@ptrCast(filter), userdata));
    }
    pub fn remove_watch(filter: *const EventFilter, userdata: ?*anyopaque) void {
        C.SDL_RemoveEventWatch(@ptrCast(filter), userdata);
    }
    pub fn filter_existing(filter: *const EventFilter, userdata: ?*anyopaque) void {
        C.SDL_FilterEvents(@ptrCast(filter), userdata);
    }
    pub fn set_enabled(event_type: EventType, enabled: bool) void {
        C.SDL_SetEventEnabled(@backingInt(event_type), enabled);
    }
    pub fn is_enabled(event_type: EventType) bool {
        return C.SDL_EventEnabled(@backingInt(event_type));
    }
    pub fn register_custom(count: c_int) EventType {
        return @fromBackingInt(C.SDL_RegisterEvents(count));
    }
    pub fn get_window(self: *const Event) ?*Window {
        return @ptrCast(C.SDL_GetWindowFromEvent(self.to_c_ptr_const()));
    }
    pub fn describe(self: *const Event, buffer: []u8) usize {
        const needed = C.SDL_GetEventDescription(self.to_c_ptr_const(), buffer.ptr, @intCast(buffer.len));
        return if (needed < 0) 0 else @intCast(needed);
    }
};

pub const EventFilter = fn (userdata: ?*anyopaque, event: ?*C.SDL_Event) callconv(.c) bool;

pub const CommonEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(CommonEvent, C.SDL_CommonEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CommonEvent, C.SDL_CommonEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(CommonEvent, C.SDL_CommonEvent).to_c;
    pub const from_c = c_non_opaque_conversions(CommonEvent, C.SDL_CommonEvent).from_c;
};

pub const DisplayEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    display_id: DisplayID = .{},
    data_1: i32 = 0,
    data_2: i32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(DisplayEvent, C.SDL_DisplayEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(DisplayEvent, C.SDL_DisplayEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(DisplayEvent, C.SDL_DisplayEvent).to_c;
    pub const from_c = c_non_opaque_conversions(DisplayEvent, C.SDL_DisplayEvent).from_c;
};

pub const WindowEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    data_1: i32 = 0,
    data_2: i32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(WindowEvent, C.SDL_WindowEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(WindowEvent, C.SDL_WindowEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(WindowEvent, C.SDL_WindowEvent).to_c;
    pub const from_c = c_non_opaque_conversions(WindowEvent, C.SDL_WindowEvent).from_c;
};

pub const KeyboardDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    keyboard_id: KeyboardID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(KeyboardDeviceEvent, C.SDL_KeyboardDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(KeyboardDeviceEvent, C.SDL_KeyboardDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(KeyboardDeviceEvent, C.SDL_KeyboardDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(KeyboardDeviceEvent, C.SDL_KeyboardDeviceEvent).from_c;
};

pub const KeyboardEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    keyboard_id: KeyboardID = .{},
    scancode: Scancode = .UNKNOWN,
    key: Keycode = .UNKNOWN,
    mod: Keymod = .{},
    raw: u16 = 0,
    down: bool = false,
    repeat: bool = false,

    pub const to_c_ptr = c_non_opaque_conversions(KeyboardEvent, C.SDL_KeyboardEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(KeyboardEvent, C.SDL_KeyboardEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(KeyboardEvent, C.SDL_KeyboardEvent).to_c;
    pub const from_c = c_non_opaque_conversions(KeyboardEvent, C.SDL_KeyboardEvent).from_c;
};

pub const TextEditEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    text: [*:0]const u8 = "",
    start: i32 = 0,
    length: i32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(TextEditEvent, C.SDL_TextEditingEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TextEditEvent, C.SDL_TextEditingEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(TextEditEvent, C.SDL_TextEditingEvent).to_c;
    pub const from_c = c_non_opaque_conversions(TextEditEvent, C.SDL_TextEditingEvent).from_c;
};

pub const TextEditCandidateEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    candidates: ?[*]const [*:0]const u8 = null,
    candidates_len: i32 = 0,
    selected_candidate: i32 = 0,
    horizontal: bool = false,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,
    _padding_3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(TextEditCandidateEvent, C.SDL_TextEditingCandidatesEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TextEditCandidateEvent, C.SDL_TextEditingCandidatesEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(TextEditCandidateEvent, C.SDL_TextEditingCandidatesEvent).to_c;
    pub const from_c = c_non_opaque_conversions(TextEditCandidateEvent, C.SDL_TextEditingCandidatesEvent).from_c;
};

pub const TextInputEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    text: ?[*:0]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(TextInputEvent, C.SDL_TextInputEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TextInputEvent, C.SDL_TextInputEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(TextInputEvent, C.SDL_TextInputEvent).to_c;
    pub const from_c = c_non_opaque_conversions(TextInputEvent, C.SDL_TextInputEvent).from_c;
};

pub const MouseDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    mouse_id: MouseID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(MouseDeviceEvent, C.SDL_MouseDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MouseDeviceEvent, C.SDL_MouseDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MouseDeviceEvent, C.SDL_MouseDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(MouseDeviceEvent, C.SDL_MouseDeviceEvent).from_c;
};

pub const MouseMotionEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    mouse_id: MouseID = .{},
    state: MouseButtonFlags = .{},
    pos: Vec2f = Vec2f{},
    delta: Vec2f = Vec2f{},

    pub const to_c_ptr = c_non_opaque_conversions(MouseMotionEvent, C.SDL_MouseMotionEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MouseMotionEvent, C.SDL_MouseMotionEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MouseMotionEvent, C.SDL_MouseMotionEvent).to_c;
    pub const from_c = c_non_opaque_conversions(MouseMotionEvent, C.SDL_MouseMotionEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *MouseMotionEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const MouseButtonEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    mouse_id: MouseID = .{},
    button: MouseButton = .LEFT,
    down: bool = false,
    clicks: u8 = 0,
    _padding: u8 = 0,
    pos: Vec2f = Vec2f{},

    pub const to_c_ptr = c_non_opaque_conversions(MouseButtonEvent, C.SDL_MouseButtonEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MouseButtonEvent, C.SDL_MouseButtonEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MouseButtonEvent, C.SDL_MouseButtonEvent).to_c;
    pub const from_c = c_non_opaque_conversions(MouseButtonEvent, C.SDL_MouseButtonEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *MouseButtonEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const MouseButton = enum(u8) {
    LEFT = C.SDL_BUTTON_LEFT,
    MIDDLE = C.SDL_BUTTON_MIDDLE,
    RIGHT = C.SDL_BUTTON_RIGHT,
    SIDE_1 = C.SDL_BUTTON_X1,
    SIDE_2 = C.SDL_BUTTON_X2,
    _,

    pub const to_c = c_enum_conversions(MouseButton, u8).to_c;
    pub const from_c = c_enum_conversions(MouseButton, u8).from_c;

    pub inline fn to_flag(self: MouseButton) MouseButtonFlags {
        return MouseButtonFlags.from_bit(@intCast(self.to_c() - 1));
    }
};

pub const MouseButtonFlags = Flags(enum(u32) {
    LEFT = C.SDL_BUTTON_LMASK,
    MIDDLE = C.SDL_BUTTON_MMASK,
    RIGHT = C.SDL_BUTTON_RMASK,
    SIDE_1 = C.SDL_BUTTON_X1MASK,
    SIDE_2 = C.SDL_BUTTON_X2MASK,
    _,
}, enum(u32) { NONE });

pub const MouseWheelEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    mouse_id: MouseID = .{},
    delta: Vec2f = Vec2f{},
    direction: MouseWheelDirection = .NORMAL,
    pos: Vec2f = Vec2f{},

    pub const to_c_ptr = c_non_opaque_conversions(MouseWheelEvent, C.SDL_MouseWheelEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MouseWheelEvent, C.SDL_MouseWheelEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MouseWheelEvent, C.SDL_MouseWheelEvent).to_c;
    pub const from_c = c_non_opaque_conversions(MouseWheelEvent, C.SDL_MouseWheelEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *MouseWheelEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const JoyAxisEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    axis: u8 = 0,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,
    _padding_3: u8 = 0,
    value: i16 = 0,
    _padding_4: u16 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(JoyAxisEvent, C.SDL_JoyAxisEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyAxisEvent, C.SDL_JoyAxisEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyAxisEvent, C.SDL_JoyAxisEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyAxisEvent, C.SDL_JoyAxisEvent).from_c;
};

pub const JoyBallEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    ball: u8 = 0,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,
    _padding_3: u8 = 0,
    delta: Vec2i16 = Vec2i16{},

    pub const to_c_ptr = c_non_opaque_conversions(JoyBallEvent, C.SDL_JoyBallEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyBallEvent, C.SDL_JoyBallEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyBallEvent, C.SDL_JoyBallEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyBallEvent, C.SDL_JoyBallEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *JoyBallEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const JoyHatEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    hat: u8 = 0,
    value: u8 = 0,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(JoyHatEvent, C.SDL_JoyHatEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyHatEvent, C.SDL_JoyHatEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyHatEvent, C.SDL_JoyHatEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyHatEvent, C.SDL_JoyHatEvent).from_c;
};

pub const JoyButtonEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    button: u8 = 0,
    down: bool = false,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(JoyButtonEvent, C.SDL_JoyButtonEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyButtonEvent, C.SDL_JoyButtonEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyButtonEvent, C.SDL_JoyButtonEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyButtonEvent, C.SDL_JoyButtonEvent).from_c;
};

pub const JoyDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(JoyDeviceEvent, C.SDL_JoyDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyDeviceEvent, C.SDL_JoyDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyDeviceEvent, C.SDL_JoyDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyDeviceEvent, C.SDL_JoyDeviceEvent).from_c;
};

pub const JoyBatteryEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    state: PowerState = .UNKNOWN,
    percent: c_int = 0,

    pub const to_c_ptr = c_non_opaque_conversions(JoyBatteryEvent, C.SDL_JoyBatteryEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JoyBatteryEvent, C.SDL_JoyBatteryEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(JoyBatteryEvent, C.SDL_JoyBatteryEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JoyBatteryEvent, C.SDL_JoyBatteryEvent).from_c;
};

pub const GamepadAxisEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    axis: GamepadAxis = .LEFTX,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,
    _padding_3: u8 = 0,
    value: i16 = 0,
    _padding_4: u16 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GamepadAxisEvent, C.SDL_GamepadAxisEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GamepadAxisEvent, C.SDL_GamepadAxisEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GamepadAxisEvent, C.SDL_GamepadAxisEvent).to_c;
    pub const from_c = c_non_opaque_conversions(GamepadAxisEvent, C.SDL_GamepadAxisEvent).from_c;
};

pub const GamepadButtonEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    button: GamepadButton = .START,
    down: bool = false,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GamepadButtonEvent, C.SDL_GamepadButtonEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GamepadButtonEvent, C.SDL_GamepadButtonEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GamepadButtonEvent, C.SDL_GamepadButtonEvent).to_c;
    pub const from_c = c_non_opaque_conversions(GamepadButtonEvent, C.SDL_GamepadButtonEvent).from_c;
};

pub const GamepadDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GamepadDeviceEvent, C.SDL_GamepadDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GamepadDeviceEvent, C.SDL_GamepadDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GamepadDeviceEvent, C.SDL_GamepadDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(GamepadDeviceEvent, C.SDL_GamepadDeviceEvent).from_c;
};

pub const GamepadTouchpadEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    touchpad: i32 = 0,
    finger: i32 = 0,
    pos: Vec2f = Vec2f{},
    pressure: f32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GamepadTouchpadEvent, C.SDL_GamepadTouchpadEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GamepadTouchpadEvent, C.SDL_GamepadTouchpadEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GamepadTouchpadEvent, C.SDL_GamepadTouchpadEvent).to_c;
    pub const from_c = c_non_opaque_conversions(GamepadTouchpadEvent, C.SDL_GamepadTouchpadEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *GamepadTouchpadEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const GamepadSensorEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    controller_id: JoystickID = .{},
    sensor: i32 = 0,
    data: [3]f32 = @splat(0.0),
    sensor_timestamp: u64 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GamepadSensorEvent, C.SDL_GamepadSensorEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GamepadSensorEvent, C.SDL_GamepadSensorEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GamepadSensorEvent, C.SDL_GamepadSensorEvent).to_c;
    pub const from_c = c_non_opaque_conversions(GamepadSensorEvent, C.SDL_GamepadSensorEvent).from_c;
};

pub const AudioDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    device_id: AudioDeviceID = .{},
    recording: bool = false,
    _padding_1: u8 = 0,
    _padding_2: u8 = 0,
    _padding_3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(AudioDeviceEvent, C.SDL_AudioDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AudioDeviceEvent, C.SDL_AudioDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AudioDeviceEvent, C.SDL_AudioDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(AudioDeviceEvent, C.SDL_AudioDeviceEvent).from_c;
};

pub const CameraDeviceEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    device_id: CameraID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(CameraDeviceEvent, C.SDL_CameraDeviceEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CameraDeviceEvent, C.SDL_CameraDeviceEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(CameraDeviceEvent, C.SDL_CameraDeviceEvent).to_c;
    pub const from_c = c_non_opaque_conversions(CameraDeviceEvent, C.SDL_CameraDeviceEvent).from_c;
};

pub const RenderEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(RenderEvent, C.SDL_RenderEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(RenderEvent, C.SDL_RenderEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(RenderEvent, C.SDL_RenderEvent).to_c;
    pub const from_c = c_non_opaque_conversions(RenderEvent, C.SDL_RenderEvent).from_c;
};

pub const TouchFingerEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    touch_id: TouchID = .{},
    finger_id: FingerID = .{},
    pos: Vec2f = Vec2f{},
    delta: Vec2f = Vec2f{},
    pressure: f32 = 0,
    window_id: WindowID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(TouchFingerEvent, C.SDL_TouchFingerEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TouchFingerEvent, C.SDL_TouchFingerEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(TouchFingerEvent, C.SDL_TouchFingerEvent).to_c;
    pub const from_c = c_non_opaque_conversions(TouchFingerEvent, C.SDL_TouchFingerEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *TouchFingerEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const PinchFingerEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    scale: f32 = 0,
    window_id: WindowID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(PinchFingerEvent, C.SDL_PinchFingerEvent).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PinchFingerEvent, C.SDL_PinchFingerEvent).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(PinchFingerEvent, C.SDL_PinchFingerEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PinchFingerEvent, C.SDL_PinchFingerEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PinchFingerEvent, C.SDL_PinchFingerEvent).from_c;
};

pub const PenProximityEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pen_id: PenID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(PenProximityEvent, C.SDL_PenProximityEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PenProximityEvent, C.SDL_PenProximityEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PenProximityEvent, C.SDL_PenProximityEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PenProximityEvent, C.SDL_PenProximityEvent).from_c;
};

pub const PenMotionEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pen_id: PenID = .{},
    pen_state: PenInputFlags = .{},
    pos: Vec2f = Vec2f{},

    pub const to_c_ptr = c_non_opaque_conversions(PenMotionEvent, C.SDL_PenMotionEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PenMotionEvent, C.SDL_PenMotionEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PenMotionEvent, C.SDL_PenMotionEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PenMotionEvent, C.SDL_PenMotionEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *PenMotionEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const PenTouchEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pen_id: PenID = .{},
    pen_state: PenInputFlags = .{},
    pos: Vec2f = Vec2f{},
    eraser: bool = false,
    down: bool = false,

    pub const to_c_ptr = c_non_opaque_conversions(PenTouchEvent, C.SDL_PenTouchEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PenTouchEvent, C.SDL_PenTouchEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PenTouchEvent, C.SDL_PenTouchEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PenTouchEvent, C.SDL_PenTouchEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *PenTouchEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const PenButtonEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pen_id: PenID = .{},
    pen_state: PenInputFlags = .{},
    pos: Vec2f = Vec2f{},
    button: u8 = 0,
    down: bool = false,

    pub const to_c_ptr = c_non_opaque_conversions(PenButtonEvent, C.SDL_PenButtonEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PenButtonEvent, C.SDL_PenButtonEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PenButtonEvent, C.SDL_PenButtonEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PenButtonEvent, C.SDL_PenButtonEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *PenButtonEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const PenAxisEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pen_id: PenID = .{},
    pen_state: PenInputFlags = .{},
    pos: Vec2f = Vec2f{},
    axis: PenAxis = .PRESSURE,
    value: f32 = 0.0,

    pub const to_c_ptr = c_non_opaque_conversions(PenAxisEvent, C.SDL_PenAxisEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PenAxisEvent, C.SDL_PenAxisEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(PenAxisEvent, C.SDL_PenAxisEvent).to_c;
    pub const from_c = c_non_opaque_conversions(PenAxisEvent, C.SDL_PenAxisEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *PenAxisEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const DropEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    pos: Vec2f = Vec2f{},
    source: ?[*]const u8 = null,
    data: ?[*]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(DropEvent, C.SDL_DropEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(DropEvent, C.SDL_DropEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(DropEvent, C.SDL_DropEvent).to_c;
    pub const from_c = c_non_opaque_conversions(DropEvent, C.SDL_DropEvent).from_c;

    pub fn convert_coords_to_render_coords(self: *DropEvent, renderer: *Renderer) Error!void {
        // VERIFY: each event struct shares the SDL_Event header layout, so its
        // address can be passed as the containing event.
        return ok_or_fail_err(C.SDL_ConvertEventToRenderCoordinates(renderer.to_c_ptr(), @ptrCast(@alignCast(self))));
    }
};

pub const ClipboardEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    owner: bool = false,
    num_mime_types: i32 = 0,
    mime_types: ?[*]const [*:0]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(ClipboardEvent, C.SDL_ClipboardEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ClipboardEvent, C.SDL_ClipboardEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(ClipboardEvent, C.SDL_ClipboardEvent).to_c;
    pub const from_c = c_non_opaque_conversions(ClipboardEvent, C.SDL_ClipboardEvent).from_c;
};

pub const SensorEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    // VERIFY(rule 4.1): the C field is SDL_SensorID (Uint32), not a bool; the
    // bool shifted every following field.
    sensor_id: SensorID = .{},
    data: [6]f32 = @splat(0),
    sensor_timestamp: u64 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(SensorEvent, C.SDL_SensorEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SensorEvent, C.SDL_SensorEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(SensorEvent, C.SDL_SensorEvent).to_c;
    pub const from_c = c_non_opaque_conversions(SensorEvent, C.SDL_SensorEvent).from_c;
};

pub const QuitEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(QuitEvent, C.SDL_QuitEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(QuitEvent, C.SDL_QuitEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(QuitEvent, C.SDL_QuitEvent).to_c;
    pub const from_c = c_non_opaque_conversions(QuitEvent, C.SDL_QuitEvent).from_c;
};

pub const UserEvent = extern struct {
    type: EventType = .NONE,
    reserved: u32 = 0,
    timestamp: u64 = 0,
    window_id: WindowID = .{},
    code: i32 = 0,
    userdata_1: ?*anyopaque = null,
    userdata_2: ?*anyopaque = null,

    pub const to_c_ptr = c_non_opaque_conversions(UserEvent, C.SDL_UserEvent).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(UserEvent, C.SDL_UserEvent).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(UserEvent, C.SDL_UserEvent).to_c;
    pub const from_c = c_non_opaque_conversions(UserEvent, C.SDL_UserEvent).from_c;
};

pub const Cursor = opaque {
    pub const to_c_ptr = c_opaque_conversions(Cursor, C.SDL_Cursor).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Cursor, C.SDL_Cursor).from_c_ptr;

    pub fn create(data: []const u8, mask: []const u8, width: c_int, height: c_int, hot_x: c_int, hot_y: c_int) Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_CreateCursor(data.ptr, mask.ptr, width, height, hot_x, hot_y));
    }
    pub fn create_color(surface: *Surface, hot_x: c_int, hot_y: c_int) Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_CreateColorCursor(surface.to_c_ptr(), hot_x, hot_y));
    }
    pub fn create_system(id: SystemCursor) Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_CreateSystemCursor(id.to_c()));
    }
    pub fn set(cursor: ?*Cursor) Error!void {
        const c_ptr: ?*C.SDL_Cursor = if (cursor) |c| c.to_c_ptr() else null;
        return ok_or_fail_err(C.SDL_SetCursor(c_ptr));
    }
    pub fn get_current() Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_GetCursor());
    }
    pub fn get_default() Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_GetDefaultCursor());
    }
    pub fn destroy(self: *Cursor) void {
        C.SDL_DestroyCursor(self.to_c_ptr());
    }
    pub fn show() Error!void {
        return ok_or_fail_err(C.SDL_ShowCursor());
    }
    pub fn hide() Error!void {
        return ok_or_fail_err(C.SDL_HideCursor());
    }
    pub fn is_visible() bool {
        return C.SDL_CursorVisible();
    }

    pub fn create_animated(frames: []const CursorFrameInfo, hot_x: c_int, hot_y: c_int) Error!*Cursor {
        return ptr_cast_or_fail_err(*Cursor, C.SDL_CreateAnimatedCursor(@ptrCast(@constCast(frames.ptr)), @intCast(frames.len), hot_x, hot_y));
    }
};

pub const SystemCursor = enum(C.SDL_SystemCursor) {
    DEFAULT = C.SDL_SYSTEM_CURSOR_DEFAULT,
    TEXT = C.SDL_SYSTEM_CURSOR_TEXT,
    WAIT = C.SDL_SYSTEM_CURSOR_WAIT,
    CROSSHAIR = C.SDL_SYSTEM_CURSOR_CROSSHAIR,
    PROGRESS = C.SDL_SYSTEM_CURSOR_PROGRESS,
    TOP_LEFT_BOT_RIGHT_RESIZE = C.SDL_SYSTEM_CURSOR_NWSE_RESIZE,
    TOP_RIGHT_BOT_LEFT_RESIZE = C.SDL_SYSTEM_CURSOR_NESW_RESIZE,
    HORIZONTAL_RESIZE = C.SDL_SYSTEM_CURSOR_EW_RESIZE,
    VERTICAL_RESIZE = C.SDL_SYSTEM_CURSOR_NS_RESIZE,
    MOVE = C.SDL_SYSTEM_CURSOR_MOVE,
    NOT_ALLOWED = C.SDL_SYSTEM_CURSOR_NOT_ALLOWED,
    POINTER = C.SDL_SYSTEM_CURSOR_POINTER,
    TOP_LEFT_RESIZE = C.SDL_SYSTEM_CURSOR_NW_RESIZE,
    TOP_RESIZE = C.SDL_SYSTEM_CURSOR_N_RESIZE,
    TOP_RIGHT_RESIZE = C.SDL_SYSTEM_CURSOR_NE_RESIZE,
    RIGHT_RESIZE = C.SDL_SYSTEM_CURSOR_E_RESIZE,
    BOT_RIGHT_RESIZE = C.SDL_SYSTEM_CURSOR_SE_RESIZE,
    BOT_RESIZE = C.SDL_SYSTEM_CURSOR_S_RESIZE,
    BOT_LEFT_RESIZE = C.SDL_SYSTEM_CURSOR_SW_RESIZE,
    LEFT_RESIZE = C.SDL_SYSTEM_CURSOR_W_RESIZE,

    pub const COUNT = C.SDL_SYSTEM_CURSOR_COUNT;

    pub const to_c = c_enum_conversions(SystemCursor, C.SDL_SystemCursor).to_c;
    pub const from_c = c_enum_conversions(SystemCursor, C.SDL_SystemCursor).from_c;
};

pub const MouseID = extern struct {
    id: u32 = 0,

    pub const VIRTUAL_FROM_TOUCH = MouseID{ .id = C.SDL_TOUCH_MOUSEID };
    pub const VIRTUAL_FROM_PEN = MouseID{ .id = C.SDL_PEN_MOUSEID };

    pub fn get_name(self: MouseID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetMouseNameForID(self.id));
    }
};

pub const PenID = extern struct {
    id: u32 = 0,

    pub fn get_device_type(id: PenID) PenDeviceType {
        return PenDeviceType.from_c(C.SDL_GetPenDeviceType(id.id));
    }
};

pub const SensorID = extern struct {
    id: u32 = 0,
    pub fn get_all() Error!OwnedArray(SensorID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetSensors(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_name(self: SensorID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetSensorNameForID(self.id));
    }
    pub fn get_type(self: SensorID) SensorType {
        return SensorType.from_c(C.SDL_GetSensorTypeForID(self.id));
    }
    pub fn get_non_portable_type(self: SensorID) c_int {
        return C.SDL_GetSensorNonPortableTypeForID(self.id);
    }
    pub fn open(self: SensorID) Error!*Sensor {
        return ptr_cast_or_fail_err(*Sensor, C.SDL_OpenSensor(self.id));
    }
    pub fn get_existing(self: SensorID) ?*Sensor {
        return @ptrCast(C.SDL_GetSensorFromID(self.id));
    }
};

pub const TouchDeviceType = enum(C.SDL_TouchDeviceType) {
    INVALID = C.SDL_TOUCH_DEVICE_INVALID,
    DIRECT = C.SDL_TOUCH_DEVICE_DIRECT,
    INDIRECT_ABSOLUTE = C.SDL_TOUCH_DEVICE_INDIRECT_ABSOLUTE,
    INDIRECT_RELATIVE = C.SDL_TOUCH_DEVICE_INDIRECT_RELATIVE,

    pub const to_c = c_enum_conversions(TouchDeviceType, C.SDL_TouchDeviceType).to_c;
    pub const from_c = c_enum_conversions(TouchDeviceType, C.SDL_TouchDeviceType).from_c;
};

pub const JoystickType = enum(C.SDL_JoystickType) {
    UNKNOWN = C.SDL_JOYSTICK_TYPE_UNKNOWN,
    GAMEPAD = C.SDL_JOYSTICK_TYPE_GAMEPAD,
    WHEEL = C.SDL_JOYSTICK_TYPE_WHEEL,
    ARCADE_STICK = C.SDL_JOYSTICK_TYPE_ARCADE_STICK,
    FLIGHT_STICK = C.SDL_JOYSTICK_TYPE_FLIGHT_STICK,
    DANCE_PAD = C.SDL_JOYSTICK_TYPE_DANCE_PAD,
    GUITAR = C.SDL_JOYSTICK_TYPE_GUITAR,
    DRUM_KIT = C.SDL_JOYSTICK_TYPE_DRUM_KIT,
    ARCADE_PAD = C.SDL_JOYSTICK_TYPE_ARCADE_PAD,
    THROTTLE = C.SDL_JOYSTICK_TYPE_THROTTLE,

    pub const COUNT = C.SDL_JOYSTICK_TYPE_COUNT;

    pub const to_c = c_enum_conversions(JoystickType, C.SDL_JoystickType).to_c;
    pub const from_c = c_enum_conversions(JoystickType, C.SDL_JoystickType).from_c;
};

pub const JoystickID = extern struct {
    id: u32 = 0,

    fn new_err(id: u32) Error!JoystickID {
        return JoystickID{ .id = try nonzero_or_null_err(id) };
    }

    pub fn new(id: u32) JoystickID {
        return JoystickID{ .id = id };
    }
    pub fn null_id() JoystickID {
        return NULL_ID;
    }
    pub const NULL_ID = JoystickID{ .id = 0 };

    pub fn get_all_gamepads() Error!GamepadsList {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_fail_err([*]JoystickID, C.SDL_GetGamepads(&len));
        return GamepadsList{ .list = ptr[0..@intCast(len)] };
    }
    pub fn is_gamepad(self: JoystickID) bool {
        return C.SDL_IsGamepad(self.id);
    }
    pub fn get_gamepad_name(self: JoystickID) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadNameForID(self.id));
    }
    pub fn get_gamepad_path(self: JoystickID) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadPathForID(self.id));
    }
    pub fn get_gamepad_player_index(self: JoystickID) Error!PlayerIndex {
        return PlayerIndex{ .index = try positive_or_null_err(C.SDL_GetGamepadPlayerIndexForID(self.id)) };
    }
    pub fn get_gamepad_guid(self: JoystickID) Error!Guid {
        return valid_guid_or_null_err(C.SDL_GetGamepadGUIDForID(self.id));
    }
    pub fn get_gamepad_vendor_code(self: JoystickID) Error!HidVendorCode {
        return HidVendorCode{ .code = try nonzero_or_null_err(C.SDL_GetGamepadVendorForID(self.id)) };
    }
    pub fn get_gamepad_product_code(self: JoystickID) Error!HidProductCode {
        return HidProductCode{ .code = try nonzero_or_null_err(C.SDL_GetGamepadProductForID(self.id)) };
    }
    pub fn get_gamepad_product_version(self: JoystickID) Error!HidProductVersion {
        return HidProductVersion{ .ver = try nonzero_or_null_err(C.SDL_GetGamepadProductVersionForID(self.id)) };
    }
    pub fn get_gamepad_type(self: JoystickID) Error!GamepadType {
        return GamepadType.from_c(C.SDL_GetGamepadTypeForID(self.id));
    }
    pub fn get_real_gamepad_type(self: JoystickID) Error!GamepadType {
        return GamepadType.from_c(C.SDL_GetRealGamepadTypeForID(self.id));
    }
    pub fn get_gamepad_mapping_string(self: JoystickID) Error!OwnedString {
        return OwnedString{ .str = try ptr_cast_or_null_err([*:0]u8, C.SDL_GetGamepadMappingForID(self.id)) };
    }
    pub fn open_gamepad(self: JoystickID) Error!*Gamepad {
        return ptr_cast_or_null_err(*Gamepad, C.SDL_OpenGamepad(self.id));
    }
    pub fn get_open_gamepad(self: JoystickID) Error!*Gamepad {
        return ptr_cast_or_null_err(*Gamepad, C.SDL_GetGamepadFromID(self.id));
    }

    pub fn get_name(id: JoystickID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetJoystickNameForID(id.id));
    }
    pub fn get_path(id: JoystickID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetJoystickPathForID(id.id));
    }
    pub fn get_player_index(id: JoystickID) c_int {
        return C.SDL_GetJoystickPlayerIndexForID(id.id);
    }
    pub fn get_guid(id: JoystickID) Guid {
        return Guid.from_c(C.SDL_GetJoystickGUIDForID(id.id));
    }
    pub fn get_vendor(id: JoystickID) u16 {
        return C.SDL_GetJoystickVendorForID(id.id);
    }
    pub fn get_product(id: JoystickID) u16 {
        return C.SDL_GetJoystickProductForID(id.id);
    }
    pub fn get_product_version(id: JoystickID) u16 {
        return C.SDL_GetJoystickProductVersionForID(id.id);
    }
    pub fn get_type(id: JoystickID) JoystickType {
        return JoystickType.from_c(C.SDL_GetJoystickTypeForID(id.id));
    }
    pub fn open(id: JoystickID) Error!*Joystick {
        return ptr_cast_or_fail_err(*Joystick, C.SDL_OpenJoystick(id.id));
    }
    pub fn get_existing(id: JoystickID) ?*Joystick {
        return @ptrCast(C.SDL_GetJoystickFromID(id.id));
    }
};

pub const Gamepad = opaque {
    pub const to_c_ptr = c_opaque_conversions(Gamepad, C.SDL_Gamepad).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Gamepad, C.SDL_Gamepad).from_c_ptr;

    pub fn set_events_enabled(state: bool) void {
        C.SDL_SetGamepadEventsEnabled(state);
    }
    pub fn update_all_gamepads() void {
        C.SDL_UpdateGamepads();
    }
    pub fn events_are_enabled() bool {
        return C.SDL_GamepadEventsEnabled();
    }
    pub fn from_player_index(index: PlayerIndex) Error!*Gamepad {
        return ptr_cast_or_null_err(*Gamepad, C.SDL_GetGamepadFromPlayerIndex(index.index));
    }
    pub fn get_properties(self: *Gamepad) Error!PropertiesID {
        return PropertiesID.new(try nonzero_or_null_err(C.SDL_GetGamepadProperties(self.to_c_ptr())));
    }
    pub fn get_id(self: *Gamepad) Error!JoystickID {
        // VERIFY: this called SDL_GetGamepadProperties instead of
        // SDL_GetGamepadID.
        return JoystickID.new_err(C.SDL_GetGamepadID(self.to_c_ptr()));
    }
    pub fn get_name(self: *Gamepad) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadName(self.to_c_ptr()));
    }
    pub fn get_path(self: *Gamepad) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGamepadPath(self.to_c_ptr()));
    }
    pub fn get_type(self: *Gamepad) Error!GamepadType {
        return GamepadType.from_c(C.SDL_GetGamepadType(self.to_c_ptr()));
    }
    pub fn get_real_type(self: *Gamepad) Error!GamepadType {
        return GamepadType.from_c(C.SDL_GetRealGamepadType(self.to_c_ptr()));
    }
    pub fn get_player_index(self: *Gamepad) Error!PlayerIndex {
        return PlayerIndex.new_err(C.SDL_GetGamepadPlayerIndex(self.to_c_ptr()));
    }
    pub fn set_player_index(self: *Gamepad, player: PlayerIndex) Error!void {
        return ok_or_fail_err(C.SDL_SetGamepadPlayerIndex(self.to_c_ptr(), player.index));
    }
    pub fn clear_player_index(self: *Gamepad) Error!void {
        return ok_or_fail_err(C.SDL_SetGamepadPlayerIndex(self.to_c_ptr(), -1));
    }
    pub fn get_vendor_code(self: *Gamepad) HidVendorCode {
        return HidVendorCode.new(C.SDL_GetGamepadVendor(self.to_c_ptr()));
    }
    pub fn get_product_code(self: *Gamepad) HidProductCode {
        return HidProductCode.new(C.SDL_GetGamepadProduct(self.to_c_ptr()));
    }
    pub fn get_product_version(self: *Gamepad) HidProductVersion {
        return HidProductVersion.new(C.SDL_GetGamepadProductVersion(self.to_c_ptr()));
    }
    pub fn get_firmware_version(self: *Gamepad) HidFirmwareVersion {
        return HidFirmwareVersion.new(C.SDL_GetGamepadFirmwareVersion(self.to_c_ptr()));
    }
    pub fn get_serial_number(self: *Gamepad) Error!HidSerialNumber {
        return HidSerialNumber.new_err(C.SDL_GetGamepadSerial(self.to_c_ptr()));
    }
    pub fn get_steam_handle(self: *Gamepad) Error!SteamHandle {
        return SteamHandle.new_err(C.SDL_GetGamepadSteamHandle(self.to_c_ptr()));
    }
    pub fn get_connection_state(self: *Gamepad) ControllerConnectionState {
        return ControllerConnectionState.from_c(C.SDL_GetGamepadConnectionState(self.to_c_ptr()));
    }
    pub fn get_power_info(self: *Gamepad) PowerInfo {
        var percent: c_int = 0;
        const state = PowerState.from_c(C.SDL_GetGamepadPowerInfo(self.to_c_ptr(), &percent));
        return PowerInfo{ .state = state, .percent = percent };
    }
    pub fn is_connected(self: *Gamepad) bool {
        return C.SDL_GamepadConnected(self.to_c_ptr());
    }
    pub fn get_joystick_api(self: *Gamepad) Error!*Joystick {
        return ptr_cast_or_null_err(*Joystick, C.SDL_GetGamepadJoystick(self.to_c_ptr()));
    }
    pub fn get_bindings(self: *Gamepad) Error!GamepadBindingList {
        var len: c_int = 0;
        const ptr = try ptr_cast_or_null_err([*]*GamepadBinding, C.SDL_GetGamepadBindings(self.to_c_ptr(), &len));
        return GamepadBindingList{ .list = ptr[0..@intCast(len)] };
    }
    pub fn has_axis(self: *Gamepad, axis: GamepadAxis) bool {
        return C.SDL_GamepadHasAxis(self.to_c_ptr(), axis.to_c());
    }
    pub fn get_axis_position(self: *Gamepad, axis: GamepadAxis) AxisPosition {
        return AxisPosition{ .val = C.SDL_GetGamepadAxis(self.to_c_ptr(), axis.to_c()) };
    }
    pub fn has_button(self: *Gamepad, button: GamepadButton) bool {
        return C.SDL_GamepadHasButton(self.to_c_ptr(), button.to_c());
    }
    pub fn get_button_state(self: *Gamepad, button: GamepadButton) KeyButtonState {
        return KeyButtonState.from_bool(C.SDL_GetGamepadButton(self.to_c_ptr(), button.to_c()));
    }
    pub fn get_label_for_face_button(self: *Gamepad, button: GamepadButton) GamepadFaceButtonLabel {
        return GamepadFaceButtonLabel.from_c(C.SDL_GetGamepadButtonLabel(self.to_c_ptr(), button.to_c()));
    }
    pub fn get_number_of_touchpads(self: *Gamepad) c_int {
        return C.SDL_GetNumGamepadTouchpads(self.to_c_ptr());
    }
    pub fn get_touchpad_max_fingers(self: *Gamepad, touchpad: c_int) c_int {
        return C.SDL_GetNumGamepadTouchpadFingers(self.to_c_ptr(), touchpad);
    }
    // VERIFY: the body used `try` but the function was not declared as an error
    // union.
    pub fn get_touchpad_finger_state(self: *Gamepad, touchpad: c_int, finger: c_int) Error!FingerState {
        var state: FingerState = undefined;
        try ok_or_null_err(C.SDL_GetGamepadTouchpadFinger(self.to_c_ptr(), touchpad, finger, @ptrCast(@alignCast(&state.state)), &state.position.x, &state.position.y, &state.pressure));
        return state;
    }
    pub fn has_sensor(self: *Gamepad, sensor: SensorType) bool {
        return C.SDL_GamepadHasSensor(self.to_c_ptr(), sensor.to_c());
    }
    pub fn set_sensor_enabled(self: *Gamepad, sensor: SensorType, state: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetGamepadSensorEnabled(self.to_c_ptr(), sensor.to_c(), state));
    }
    pub fn is_sensor_enabled(self: *Gamepad, sensor: SensorType) bool {
        return C.SDL_GamepadSensorEnabled(self.to_c_ptr(), sensor.to_c());
    }
    pub fn close(self: *Gamepad) void {
        C.SDL_CloseGamepad(self.to_c_ptr());
    }

    pub const AxisMax = C.SDL_JOYSTICK_AXIS_MAX;
    pub const AxisMin = C.SDL_JOYSTICK_AXIS_MIN;

    pub const Props = struct {
        pub const HAS_MONO_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_MONO_LED_BOOLEAN);
        pub const HAS_RGB_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_RGB_LED_BOOLEAN);
        pub const HAS_PLAYER_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_PLAYER_LED_BOOLEAN);
        pub const HAS_RUMBLE = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_RUMBLE_BOOLEAN);
        pub const HAS_TRIGGER_RUMBLE = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_TRIGGER_RUMBLE_BOOLEAN);
    };

    pub fn add_mapping(mapping: [:0]const u8) c_int {
        return C.SDL_AddGamepadMapping(mapping.ptr);
    }
    pub fn add_mappings_from_io(stream: *IoStream, close_stream: bool) c_int {
        return C.SDL_AddGamepadMappingsFromIO(stream.to_c(), close_stream);
    }
    pub fn add_mappings_from_file(path: [:0]const u8) c_int {
        return C.SDL_AddGamepadMappingsFromFile(path.ptr);
    }
    pub fn reload_mappings() Error!void {
        return ok_or_fail_err(C.SDL_ReloadGamepadMappings());
    }
    pub fn get_all_mappings() Error!StringList {
        var count: c_int = 0;
        const ptr = C.SDL_GetGamepadMappings(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_mapping_for_guid(guid: Guid) Error!OwnedString {
        const ptr = C.SDL_GetGamepadMappingForGUID(guid.to_c());
        if (ptr == null) return Error.SDL_null_value;
        return .{ .str = @ptrCast(ptr) };
    }
    pub fn get_mapping(gamepad: *Gamepad) Error!OwnedString {
        const ptr = C.SDL_GetGamepadMapping(gamepad.to_c_ptr());
        if (ptr == null) return Error.SDL_null_value;
        return .{ .str = @ptrCast(ptr) };
    }
    pub fn set_mapping(instance_id: JoystickID, mapping: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetGamepadMapping(instance_id.id, mapping.ptr));
    }
    pub fn is_any_connected() bool {
        return C.SDL_HasGamepad();
    }
    pub fn get_sensor_data_rate(gamepad: *Gamepad, sensor_type: SensorType) f32 {
        return C.SDL_GetGamepadSensorDataRate(gamepad.to_c_ptr(), sensor_type.to_c());
    }
    pub fn get_sensor_data(gamepad: *Gamepad, sensor_type: SensorType, data: []f32) Error!void {
        return ok_or_fail_err(C.SDL_GetGamepadSensorData(gamepad.to_c_ptr(), sensor_type.to_c(), data.ptr, @intCast(data.len)));
    }
    pub fn rumble(gamepad: *Gamepad, low: u16, high: u16, duration_ms: u32) Error!void {
        return ok_or_fail_err(C.SDL_RumbleGamepad(gamepad.to_c_ptr(), low, high, duration_ms));
    }
    pub fn rumble_triggers(gamepad: *Gamepad, left: u16, right: u16, duration_ms: u32) Error!void {
        return ok_or_fail_err(C.SDL_RumbleGamepadTriggers(gamepad.to_c_ptr(), left, right, duration_ms));
    }
    pub fn set_led(gamepad: *Gamepad, red: u8, green: u8, blue: u8) Error!void {
        return ok_or_fail_err(C.SDL_SetGamepadLED(gamepad.to_c_ptr(), red, green, blue));
    }
    pub fn send_effect(gamepad: *Gamepad, data: []const u8) Error!void {
        return ok_or_fail_err(C.SDL_SendGamepadEffect(gamepad.to_c_ptr(), data.ptr, @intCast(data.len)));
    }
    pub fn get_apple_symbol_name_for_button(gamepad: *Gamepad, button: GamepadButton) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetGamepadAppleSFSymbolsNameForButton(gamepad.to_c_ptr(), button.to_c()));
    }
    pub fn get_apple_symbol_name_for_axis(gamepad: *Gamepad, axis: GamepadAxis) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetGamepadAppleSFSymbolsNameForAxis(gamepad.to_c_ptr(), axis.to_c()));
    }
};

pub const Joystick = opaque {
    pub const to_c_ptr = c_opaque_conversions(Joystick, C.SDL_Joystick).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Joystick, C.SDL_Joystick).from_c_ptr;

    pub const AxisMax = C.SDL_JOYSTICK_AXIS_MAX;
    pub const AxisMin = C.SDL_JOYSTICK_AXIS_MIN;

    pub const Props = struct {
        pub const HAS_MONO_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_MONO_LED_BOOLEAN);
        pub const HAS_RGB_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_RGB_LED_BOOLEAN);
        pub const HAS_PLAYER_LED = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_PLAYER_LED_BOOLEAN);
        pub const HAS_RUMBLE = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_RUMBLE_BOOLEAN);
        pub const HAS_TRIGGER_RUMBLE = Property.new(.BOOLEAN, C.SDL_PROP_JOYSTICK_CAP_TRIGGER_RUMBLE_BOOLEAN);
    };

    pub fn lock_all() void {
        C.SDL_LockJoysticks();
    }
    pub fn unlock_all() void {
        C.SDL_UnlockJoysticks();
    }
    pub fn is_connected() bool {
        return C.SDL_HasJoystick();
    }
    pub fn get_all() Error!OwnedArray(JoystickID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetJoysticks(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_from_player_index(player_index: c_int) ?*Joystick {
        return @ptrCast(C.SDL_GetJoystickFromPlayerIndex(player_index));
    }
    pub fn attach_virtual(desc: *const VirtualJoystickDesc) Error!JoystickID {
        const id = C.SDL_AttachVirtualJoystick(@ptrCast(desc));
        if (id == 0) return Error.SDL_operation_failure;
        return .{ .id = id };
    }
    pub fn detach_virtual(id: JoystickID) Error!void {
        return ok_or_fail_err(C.SDL_DetachVirtualJoystick(id.id));
    }
    pub fn is_virtual(id: JoystickID) bool {
        return C.SDL_IsJoystickVirtual(id.id);
    }
    pub fn set_events_enabled(enabled: bool) void {
        C.SDL_SetJoystickEventsEnabled(enabled);
    }
    pub fn events_enabled() bool {
        return C.SDL_JoystickEventsEnabled();
    }
    pub fn update_all() void {
        C.SDL_UpdateJoysticks();
    }

    pub fn set_virtual_axis(joystick: *Joystick, axis: c_int, value: i16) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickVirtualAxis(joystick.to_c_ptr(), axis, value));
    }
    pub fn set_virtual_ball(joystick: *Joystick, ball: c_int, dx: i16, dy: i16) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickVirtualBall(joystick.to_c_ptr(), ball, dx, dy));
    }
    pub fn set_virtual_button(joystick: *Joystick, button: c_int, down: bool) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickVirtualButton(joystick.to_c_ptr(), button, down));
    }
    pub fn set_virtual_hat(joystick: *Joystick, hat: c_int, value: u8) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickVirtualHat(joystick.to_c_ptr(), hat, value));
    }
    pub fn set_virtual_touchpad(joystick: *Joystick, touchpad: c_int, finger: c_int, down: bool, x: f32, y: f32, pressure: f32) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickVirtualTouchpad(joystick.to_c_ptr(), touchpad, finger, down, x, y, pressure));
    }
    pub fn send_virtual_sensor_data(joystick: *Joystick, sensor_type: SensorType, timestamp: u64, data: []const f32) Error!void {
        return ok_or_fail_err(C.SDL_SendJoystickVirtualSensorData(joystick.to_c_ptr(), sensor_type.to_c(), timestamp, data.ptr, @intCast(data.len)));
    }
    pub fn get_properties(joystick: *Joystick) PropertiesID {
        return .{ .id = C.SDL_GetJoystickProperties(joystick.to_c_ptr()) };
    }
    pub fn get_name(joystick: *Joystick) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetJoystickName(joystick.to_c_ptr()));
    }
    pub fn get_path(joystick: *Joystick) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetJoystickPath(joystick.to_c_ptr()));
    }
    pub fn get_player_index(joystick: *Joystick) c_int {
        return C.SDL_GetJoystickPlayerIndex(joystick.to_c_ptr());
    }
    pub fn set_player_index(joystick: *Joystick, player_index: c_int) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickPlayerIndex(joystick.to_c_ptr(), player_index));
    }
    pub fn get_guid(joystick: *Joystick) Guid {
        return Guid.from_c(C.SDL_GetJoystickGUID(joystick.to_c_ptr()));
    }
    pub fn get_vendor(joystick: *Joystick) u16 {
        return C.SDL_GetJoystickVendor(joystick.to_c_ptr());
    }
    pub fn get_product(joystick: *Joystick) u16 {
        return C.SDL_GetJoystickProduct(joystick.to_c_ptr());
    }
    pub fn get_product_version(joystick: *Joystick) u16 {
        return C.SDL_GetJoystickProductVersion(joystick.to_c_ptr());
    }
    pub fn get_firmware_version(joystick: *Joystick) u16 {
        return C.SDL_GetJoystickFirmwareVersion(joystick.to_c_ptr());
    }
    pub fn get_serial(joystick: *Joystick) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetJoystickSerial(joystick.to_c_ptr()));
    }
    pub fn get_type(joystick: *Joystick) JoystickType {
        return JoystickType.from_c(C.SDL_GetJoystickType(joystick.to_c_ptr()));
    }
    pub const GuidInfo = struct { vendor: u16, product: u16, version: u16, crc16: u16 };
    pub fn get_guid_info(guid: Guid) GuidInfo {
        var vendor: u16 = 0;
        var product: u16 = 0;
        var version: u16 = 0;
        var crc16: u16 = 0;
        C.SDL_GetJoystickGUIDInfo(guid.to_c(), &vendor, &product, &version, &crc16);
        return .{ .vendor = vendor, .product = product, .version = version, .crc16 = crc16 };
    }
    pub fn connected(joystick: *Joystick) bool {
        return C.SDL_JoystickConnected(joystick.to_c_ptr());
    }
    pub fn get_id(joystick: *Joystick) JoystickID {
        return .{ .id = C.SDL_GetJoystickID(joystick.to_c_ptr()) };
    }
    pub fn get_num_axes(joystick: *Joystick) c_int {
        return C.SDL_GetNumJoystickAxes(joystick.to_c_ptr());
    }
    pub fn get_num_balls(joystick: *Joystick) c_int {
        return C.SDL_GetNumJoystickBalls(joystick.to_c_ptr());
    }
    pub fn get_num_hats(joystick: *Joystick) c_int {
        return C.SDL_GetNumJoystickHats(joystick.to_c_ptr());
    }
    pub fn get_num_buttons(joystick: *Joystick) c_int {
        return C.SDL_GetNumJoystickButtons(joystick.to_c_ptr());
    }
    pub fn get_axis(joystick: *Joystick, axis: c_int) i16 {
        return C.SDL_GetJoystickAxis(joystick.to_c_ptr(), axis);
    }
    pub fn get_axis_initial_state(joystick: *Joystick, axis: c_int) ?i16 {
        var state: i16 = 0;
        if (!C.SDL_GetJoystickAxisInitialState(joystick.to_c_ptr(), axis, &state)) return null;
        return state;
    }
    pub fn get_ball(joystick: *Joystick, ball: c_int) ?Vec2i {
        var dx: c_int = 0;
        var dy: c_int = 0;
        if (!C.SDL_GetJoystickBall(joystick.to_c_ptr(), ball, &dx, &dy)) return null;
        return .new(dx, dy);
    }
    pub fn get_hat(joystick: *Joystick, hat: c_int) u8 {
        return C.SDL_GetJoystickHat(joystick.to_c_ptr(), hat);
    }
    pub fn get_button(joystick: *Joystick, button: c_int) bool {
        return C.SDL_GetJoystickButton(joystick.to_c_ptr(), button);
    }
    pub fn rumble(joystick: *Joystick, low: u16, high: u16, duration_ms: u32) Error!void {
        return ok_or_fail_err(C.SDL_RumbleJoystick(joystick.to_c_ptr(), low, high, duration_ms));
    }
    pub fn rumble_triggers(joystick: *Joystick, left: u16, right: u16, duration_ms: u32) Error!void {
        return ok_or_fail_err(C.SDL_RumbleJoystickTriggers(joystick.to_c_ptr(), left, right, duration_ms));
    }
    pub fn set_led(joystick: *Joystick, red: u8, green: u8, blue: u8) Error!void {
        return ok_or_fail_err(C.SDL_SetJoystickLED(joystick.to_c_ptr(), red, green, blue));
    }
    pub fn send_effect(joystick: *Joystick, data: []const u8) Error!void {
        return ok_or_fail_err(C.SDL_SendJoystickEffect(joystick.to_c_ptr(), data.ptr, @intCast(data.len)));
    }
    pub fn close(joystick: *Joystick) void {
        C.SDL_CloseJoystick(joystick.to_c_ptr());
    }
    pub fn get_connection_state(joystick: *Joystick) JoystickConnectionState {
        return JoystickConnectionState.from_c(C.SDL_GetJoystickConnectionState(joystick.to_c_ptr()));
    }
    pub fn get_power_info(joystick: *Joystick) PowerInfoWithTime {
        var percent: c_int = 0;
        const state = C.SDL_GetJoystickPowerInfo(joystick.to_c_ptr(), &percent);
        return .{ .state = PowerState.from_c(state), .percent = percent, .time_left = -1 };
    }
};

pub const JoystickHatPos = Flags(enum(u8) {
    CENTERED = C.SDL_HAT_CENTERED,
    UP = C.SDL_HAT_UP,
    RIGHT = C.SDL_HAT_RIGHT,
    DOWN = C.SDL_HAT_DOWN,
    LEFT = C.SDL_HAT_LEFT,
    RIGHT_UP = C.SDL_HAT_RIGHTUP,
    RIGHT_DOWN = C.SDL_HAT_RIGHTDOWN,
    LEFT_UP = C.SDL_HAT_LEFTUP,
    LEFT_DOWN = C.SDL_HAT_LEFTDOWN,
}, enum(u8) {
    NOT_CENTERED = C.SDL_HAT_UP | C.SDL_HAT_RIGHT | C.SDL_HAT_DOWN | C.SDL_HAT_LEFT,
});

pub const VirtualJoystickTouchpadDesc = extern struct {
    num_fingers: u16 = 0,
    _padding: [3]u16 = @splat(0),

    pub const to_c_ptr = c_non_opaque_conversions(VirtualJoystickTouchpadDesc, C.SDL_VirtualJoystickTouchpadDesc).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VirtualJoystickTouchpadDesc, C.SDL_VirtualJoystickTouchpadDesc).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(VirtualJoystickTouchpadDesc, C.SDL_VirtualJoystickTouchpadDesc).to_c;
    pub const from_c = c_non_opaque_conversions(VirtualJoystickTouchpadDesc, C.SDL_VirtualJoystickTouchpadDesc).from_c;
};

pub const VirtualJoystickSensorDesc = extern struct {
    type: SensorType = .UNKNOWN,
    rate: f32 = 0.0,

    pub const to_c_ptr = c_non_opaque_conversions(VirtualJoystickSensorDesc, C.SDL_VirtualJoystickSensorDesc).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VirtualJoystickSensorDesc, C.SDL_VirtualJoystickSensorDesc).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(VirtualJoystickSensorDesc, C.SDL_VirtualJoystickSensorDesc).to_c;
    pub const from_c = c_non_opaque_conversions(VirtualJoystickSensorDesc, C.SDL_VirtualJoystickSensorDesc).from_c;
};

pub const VirtualJoystickDesc = extern struct {
    version: u32 = 0,
    type: u16 = 0,
    _padding: u16 = 0,
    vendor_id: HidVendorCode = .{},
    product_id: HidProductCode = .{},
    num_axes: u16 = 0,
    num_buttons: u16 = 0,
    num_balls: u16 = 0,
    num_hats: u16 = 0,
    num_touchpads: u16 = 0,
    num_sensors: u16 = 0,
    _padding2: [2]u16 = @splat(0),
    button_mask: u32 = 0,
    axis_mask: u32 = 0,
    name: ?[*:0]const u8 = null,
    touchpads: ?[*]const VirtualJoystickTouchpadDesc = null,
    sensors: ?[*]const VirtualJoystickSensorDesc = null,
    userdata: ?*anyopaque = null,
    update: ?*const fn (userdata: ?*anyopaque) callconv(.c) void = null,
    set_player_index: ?*const fn (userdata: ?*anyopaque, player_index: c_int) callconv(.c) void = null,
    rumble: ?*const fn (userdata: ?*anyopaque, low_freq: u16, high_freq: u16) callconv(.c) bool = null,
    rumble_triggers: ?*const fn (userdata: ?*anyopaque, left_trigger: u16, right_trigger: u16) callconv(.c) bool = null,
    set_LED: ?*const fn (userdata: ?*anyopaque, red: u8, green: u8, blue: u8) callconv(.c) bool = null,
    send_effect: ?*const fn (userdata: ?*anyopaque, effect_data: ?*const anyopaque, effect_data_len: c_int) callconv(.c) bool = null,
    set_sensors_enabled: ?*const fn (userdata: ?*anyopaque, enabled: bool) callconv(.c) bool = null,
    cleanup: ?*const fn (userdata: ?*anyopaque) callconv(.c) void = null,

    pub const to_c_ptr = c_non_opaque_conversions(VirtualJoystickDesc, C.SDL_VirtualJoystickDesc).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VirtualJoystickDesc, C.SDL_VirtualJoystickDesc).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(VirtualJoystickDesc, C.SDL_VirtualJoystickDesc).to_c;
    pub const from_c = c_non_opaque_conversions(VirtualJoystickDesc, C.SDL_VirtualJoystickDesc).from_c;
};

pub const HidInitHandle = extern struct {
    is_open: bool = false,

    pub inline fn open() Error!HidInitHandle {
        _ = try greater_than_or_equal_to_zero_or_fail_err(C.SDL_hid_init());
        return HidInitHandle{ .is_open = true };
    }
    pub inline fn close(self: *HidInitHandle) Error!void {
        _ = try greater_than_or_equal_to_zero_or_fail_err(C.SDL_hid_exit());
        self.is_open = false;
    }
};

pub const HidDeviceChangeTracker = extern struct {
    // VERIFY: the methods referenced a non-existent `prev_count` field and then
    // compared the new count against a separate `counter` field, so changes
    // were never detected correctly.
    prev_count: u32 = 0,
    changed_this_frame: bool = false,

    pub inline fn new() HidDeviceChangeTracker {
        return HidDeviceChangeTracker{ .prev_count = 0, .changed_this_frame = false };
    }

    pub inline fn check_for_changes(self: *HidDeviceChangeTracker) void {
        const old_count = self.prev_count;
        self.prev_count = C.SDL_hid_device_change_count();
        self.changed_this_frame = self.changed_this_frame or (old_count != self.prev_count);
    }
    pub inline fn start_new_frame(self: *HidDeviceChangeTracker) void {
        self.changed_this_frame = false;
    }
    pub inline fn start_new_frame_and_check_for_changes(self: *HidDeviceChangeTracker) void {
        const old_count = self.prev_count;
        self.prev_count = C.SDL_hid_device_change_count();
        self.changed_this_frame = old_count != self.prev_count;
    }
};

pub const HidDevice = opaque {
    pub const to_c_ptr = c_opaque_conversions(HidDevice, C.SDL_hid_device).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(HidDevice, C.SDL_hid_device).from_c_ptr;

    pub fn open(vendor_id: u16, product_id: u16, serial_number: ?[*:0]const C.wchar_t) Error!*HidDevice {
        return ptr_cast_or_fail_err(*HidDevice, C.SDL_hid_open(vendor_id, product_id, serial_number));
    }
    pub fn open_path(path: [:0]const u8) Error!*HidDevice {
        return ptr_cast_or_fail_err(*HidDevice, C.SDL_hid_open_path(path.ptr));
    }
    pub fn get_properties(device: *HidDevice) PropertiesID {
        return .{ .id = C.SDL_hid_get_properties(device.to_c_ptr()) };
    }
    pub fn write(device: *HidDevice, data: []const u8) Error!usize {
        const result = C.SDL_hid_write(device.to_c_ptr(), data.ptr, data.len);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn read_timeout(device: *HidDevice, buffer: []u8, timeout_ms: c_int) Error!usize {
        const result = C.SDL_hid_read_timeout(device.to_c_ptr(), buffer.ptr, buffer.len, timeout_ms);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn read(device: *HidDevice, buffer: []u8) Error!usize {
        const result = C.SDL_hid_read(device.to_c_ptr(), buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn set_nonblocking(device: *HidDevice, nonblocking: bool) Error!void {
        return ok_or_fail_err(C.SDL_hid_set_nonblocking(device.to_c_ptr(), @intFromBool(nonblocking)) == 0);
    }
    pub fn send_feature_report(device: *HidDevice, data: []const u8) Error!usize {
        const result = C.SDL_hid_send_feature_report(device.to_c_ptr(), data.ptr, data.len);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn get_feature_report(device: *HidDevice, buffer: []u8) Error!usize {
        const result = C.SDL_hid_get_feature_report(device.to_c_ptr(), buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn get_input_report(device: *HidDevice, buffer: []u8) Error!usize {
        const result = C.SDL_hid_get_input_report(device.to_c_ptr(), buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return @intCast(result);
    }
    pub fn close(device: *HidDevice) Error!void {
        return ok_or_fail_err(C.SDL_hid_close(device.to_c_ptr()) == 0);
    }
    fn read_wide_string(device: *HidDevice, buffer: []C.wchar_t, comptime getter: anytype) Error![]C.wchar_t {
        const result = getter(device.to_c_ptr(), buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return buffer[0..@intCast(result)];
    }
    pub fn get_manufacturer_string(device: *HidDevice, buffer: []C.wchar_t) Error![]C.wchar_t {
        return read_wide_string(device, buffer, C.SDL_hid_get_manufacturer_string);
    }
    pub fn get_product_string(device: *HidDevice, buffer: []C.wchar_t) Error![]C.wchar_t {
        return read_wide_string(device, buffer, C.SDL_hid_get_product_string);
    }
    pub fn get_serial_number_string(device: *HidDevice, buffer: []C.wchar_t) Error![]C.wchar_t {
        return read_wide_string(device, buffer, C.SDL_hid_get_serial_number_string);
    }
    pub fn get_indexed_string(device: *HidDevice, index: c_int, buffer: []C.wchar_t) Error![]C.wchar_t {
        const result = C.SDL_hid_get_indexed_string(device.to_c_ptr(), index, buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return buffer[0..@intCast(result)];
    }
    pub fn get_device_info(device: *HidDevice) ?*const HidDeviceInfo {
        return @ptrCast(C.SDL_hid_get_device_info(device.to_c_ptr()));
    }
    pub fn get_report_descriptor(device: *HidDevice, buffer: []u8) Error![]u8 {
        const result = C.SDL_hid_get_report_descriptor(device.to_c_ptr(), buffer.ptr, buffer.len);
        if (result < 0) return Error.SDL_operation_failure;
        return buffer[0..@intCast(result)];
    }
    pub fn ble_scan(active: bool) void {
        C.SDL_hid_ble_scan(active);
    }
};

pub const HidBusType = enum(C.SDL_hid_bus_type) {
    UNKNOWN = C.SDL_HID_API_BUS_UNKNOWN,
    USB = C.SDL_HID_API_BUS_USB,
    BLUETOOTH = C.SDL_HID_API_BUS_BLUETOOTH,
    I2C = C.SDL_HID_API_BUS_I2C,
    SPI = C.SDL_HID_API_BUS_SPI,

    pub const to_c = c_enum_conversions(HidBusType, C.SDL_hid_bus_type).to_c;
    pub const from_c = c_enum_conversions(HidBusType, C.SDL_hid_bus_type).from_c;
};

pub const HidDeviceInfo = extern struct {
    path: ?[*:0]u8 = null,
    vendor_id: c_ushort = 0,
    product_id: c_ushort = 0,
    serial_number: ?[*:0]C.wchar_t = null,
    release_number: c_ushort = 0,
    manufacturer_string: ?[*:0]C.wchar_t = null,
    product_string: ?[*:0]C.wchar_t = null,
    usage_page: c_ushort = 0,
    usage: c_ushort = 0,
    interface_number: c_int = 0,
    interface_class: c_int = 0,
    interface_subclass: c_int = 0,
    interface_protocol: c_int = 0,
    bus_type: HidBusType = .UNKNOWN,
    next: ?*HidDeviceInfo = null,

    pub const to_c_ptr = c_non_opaque_conversions(HidDeviceInfo, C.SDL_hid_device_info).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(HidDeviceInfo, C.SDL_hid_device_info).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(HidDeviceInfo, C.SDL_hid_device_info).to_c;
    pub const from_c = c_non_opaque_conversions(HidDeviceInfo, C.SDL_hid_device_info).from_c;
};

pub const HidList = struct {
    first: *HidDeviceInfo,

    pub fn get_all_matching_devices(vendor_code: HidVendorCode, product_code: HidProductCode) Error!HidList {
        const ptr = try ptr_cast_or_null_err(*HidDeviceInfo, C.SDL_hid_enumerate(vendor_code.code, product_code.code));
        return HidList{
            .first = ptr,
        };
    }
    pub fn free(self: HidList) void {
        C.SDL_hid_free_enumeration(self.first.to_c_ptr());
    }
};

pub const Finger = extern struct {
    id: FingerID = .{},
    position: Vec2f = .{},
    pressure: f32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(Finger, C.SDL_Finger).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Finger, C.SDL_Finger).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Finger, C.SDL_Finger).to_c;
    pub const from_c = c_non_opaque_conversions(Finger, C.SDL_Finger).from_c;
};

// VERIFY(rule 4.1): KeyButtonState is a u1 enum, which is not extern
// compatible; this is a helper type rather than a C ABI struct.
pub const FingerState = struct {
    state: KeyButtonState,
    position: Vec2f,
    pressure: f32,
};

pub const KeyButtonState = enum(u1) {
    UP = 0,
    DOWN = 1,

    pub inline fn is_down(self: KeyButtonState) bool {
        return self.to_bool();
    }
    pub inline fn is_up(self: KeyButtonState) bool {
        return !self.to_bool();
    }

    pub inline fn from_bool(val: bool) KeyButtonState {
        return @fromBackingInt(@intCast(@intFromBool(val)));
    }
    pub inline fn to_bool(self: KeyButtonState) bool {
        return @bitCast(@backingInt(self));
    }
};

pub const SensorType = enum(c_int) {
    INVALID = C.SDL_SENSOR_INVALID,
    UNKNOWN = C.SDL_SENSOR_UNKNOWN,
    ACCEL = C.SDL_SENSOR_ACCEL,
    GYRO = C.SDL_SENSOR_GYRO,
    ACCEL_L = C.SDL_SENSOR_ACCEL_L,
    GYRO_L = C.SDL_SENSOR_GYRO_L,
    ACCEL_R = C.SDL_SENSOR_ACCEL_R,
    GYRO_R = C.SDL_SENSOR_GYRO_R,

    pub const to_c = c_enum_conversions(SensorType, c_int).to_c;
    pub const from_c = c_enum_conversions(SensorType, c_int).from_c;
};

pub const AxisPosition = extern struct {
    val: i16,

    pub fn to_percent(self: AxisPosition) f32 {
        // VERIFY: the clamp bounds were reversed, making the result always -1.0.
        return @max(-1.0, @min(1.0, @as(f32, @floatFromInt(self.val)) / 32767.0));
    }
    pub fn from_percent(percent: f32) AxisPosition {
        // VERIFY: the clamp bounds were reversed, and the integer result was
        // returned directly instead of being stored in AxisPosition.val.
        return AxisPosition{ .val = @intFromFloat(@max(-32767.0, @min(32767.0, percent * 32767.0))) };
    }
};

// VERIFY(rule 4.1): extern structs cannot contain Zig slices.
pub const GamepadBindingList = struct {
    list: []*GamepadBinding,

    pub fn free(self: GamepadBindingList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

pub const GamepadBinding = extern struct {
    input_type: GamepadBindingType,
    input_details: GamepadBindingInput,
    output_type: GamepadBindingType,
    output_details: GamepadBindingOutput,
};
pub const GamepadBindingInput = extern struct {
    button: GamepadButtonInputBinding,
    axis: GamepadAxisInputBinding,
    hat: GamepadHatInputBinding,
};
pub const GamepadBindingOutput = extern struct {
    button: GamepadButtonOutputBinding,
    axis: GamepadAxisOutputBinding,
};
pub const GamepadButtonOutputBinding = extern struct {
    id: GamepadButton,
};
pub const GamepadButtonInputBinding = extern struct {
    id: c_int,
};
pub const GamepadHatInputBinding = extern struct {
    id: c_int,
    mask: c_int,
};
pub const GamepadAxisInputBinding = extern struct {
    axis: c_int,
    min: c_int,
    max: c_int,
};
pub const GamepadAxisOutputBinding = extern struct {
    axis: GamepadAxis,
    min: c_int,
    max: c_int,
};

pub const PowerInfo = extern struct {
    state: PowerState,
    percent: c_int,
};

pub const PowerInfoWithTime = extern struct {
    state: PowerState,
    percent: c_int,
    time_left: c_int,
};

pub const ControllerConnectionState = enum(c_int) {
    INVALID = C.SDL_JOYSTICK_CONNECTION_INVALID,
    UNKNOWN = C.SDL_JOYSTICK_CONNECTION_UNKNOWN,
    WIRED = C.SDL_JOYSTICK_CONNECTION_WIRED,
    WIRELESS = C.SDL_JOYSTICK_CONNECTION_WIRELESS,

    pub const to_c = c_enum_conversions(ControllerConnectionState, c_int).to_c;
    pub const from_c = c_enum_conversions(ControllerConnectionState, c_int).from_c;
};

/// https://partner.steamgames.com/doc/api/ISteamInput#InputHandle_t
pub const SteamHandle = extern struct {
    handle: u64 = 0,

    inline fn new_err(handle: u64) Error!SteamHandle {
        return SteamHandle{ .handle = try nonzero_or_null_err(handle) };
    }
    pub inline fn steam_handle(handle: u64) SteamHandle {
        return SteamHandle{ .handle = handle };
    }
    pub inline fn null_steam_handle() SteamHandle {
        return NULL_HANDLE;
    }
    pub const NULL_HANDLE = SteamHandle{ .handle = 0 };
};

pub const HidVendorCode = extern struct {
    code: u16 = 0,

    inline fn new(code: u16) HidVendorCode {
        return HidVendorCode{ .code = code };
    }
    pub inline fn vendor_code(code: u16) HidVendorCode {
        return HidVendorCode{ .code = code };
    }
};
pub const HidProductCode = extern struct {
    code: u16 = 0,

    inline fn new(code: u16) HidProductCode {
        return HidProductCode{ .code = code };
    }
    pub inline fn product_code(code: u16) HidProductCode {
        return HidProductCode{ .code = code };
    }
};
pub const HidProductVersion = extern struct {
    ver: u16 = 0,

    inline fn new(ver: u16) HidProductVersion {
        return HidProductVersion{ .ver = ver };
    }
    pub inline fn product_version(ver: u16) HidProductVersion {
        return HidProductVersion{ .ver = ver };
    }
};
pub const HidFirmwareVersion = extern struct {
    ver: u16 = 0,

    inline fn new(ver: u16) HidFirmwareVersion {
        return HidFirmwareVersion{ .ver = ver };
    }
    pub inline fn firmware_version(ver: u16) HidFirmwareVersion {
        return HidFirmwareVersion{ .ver = ver };
    }
};
pub const HidSerialNumber = extern struct {
    serial: [*:0]const u8,

    inline fn new_err(ser: [*c]const u8) Error!HidSerialNumber {
        return HidSerialNumber{ .serial = try ptr_cast_or_null_err([*:0]const u8, ser) };
    }
    pub inline fn serial_number(serial: [*:0]const u8) HidSerialNumber {
        return HidSerialNumber{ .serial = serial };
    }
};

pub const PlayerIndex = extern struct {
    index: c_int = 0,

    fn new_err(idx: c_int) Error!PlayerIndex {
        return PlayerIndex{ .index = @intCast(try positive_or_null_err(idx)) };
    }

    pub fn player_index(idx: c_int) PlayerIndex {
        return PlayerIndex{ .index = idx };
    }
    pub fn null_player_idx() PlayerIndex {
        return NULL_IDX;
    }
    pub const NULL_IDX = PlayerIndex{ .index = -1 };
};

pub const GamepadsList = struct {
    list: []JoystickID,

    pub fn free(self: GamepadsList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

pub const Guid = extern struct {
    data: [16]u8 = @splat(0),

    pub const to_c_ptr = c_non_opaque_conversions(Guid, C.SDL_GUID).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Guid, C.SDL_GUID).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Guid, C.SDL_GUID).to_c;
    pub const from_c = c_non_opaque_conversions(Guid, C.SDL_GUID).from_c;

    pub fn to_string(guid: Guid, buffer: []u8) Error![:0]u8 {
        if (buffer.len < 33) return Error.SDL_invalid_value;
        C.SDL_GUIDToString(guid.to_c(), buffer.ptr, @intCast(buffer.len));
        const length = std.mem.len(@as([*:0]const u8, @ptrCast(buffer.ptr)));
        return buffer[0..length :0];
    }
    pub fn from_string(str: [:0]const u8) Guid {
        return Guid.from_c(C.SDL_StringToGUID(str.ptr));
    }
};

pub const CameraID = extern struct {
    id: u32 = 0,
    pub fn get_driver_count() c_int {
        return C.SDL_GetNumCameraDrivers();
    }
    pub fn get_driver_name(index: c_int) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetCameraDriver(index));
    }
    pub fn get_current_driver_name() ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetCurrentCameraDriver());
    }
    pub fn get_all() Error!OwnedArray(CameraID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetCameras(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_supported_formats(self: CameraID) Error!CameraSpecList {
        var count: c_int = 0;
        const ptr = C.SDL_GetCameraSupportedFormats(self.id, &count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .list = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_name(self: CameraID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetCameraName(self.id));
    }
    pub fn get_position(self: CameraID) CameraPosition {
        return CameraPosition.from_c(C.SDL_GetCameraPosition(self.id));
    }
    pub fn open(self: CameraID, spec: ?*const CameraSpec) Error!*Camera {
        const spec_ptr: ?*const C.SDL_CameraSpec = if (spec) |s| s.to_c_ptr_const() else null;
        return ptr_cast_or_fail_err(*Camera, C.SDL_OpenCamera(self.id, spec_ptr));
    }
};

pub const TouchID = extern struct {
    id: u64 = 0,

    // VERIFY: these were MouseIDs even though they are TouchID constants.
    pub const VIRTUAL_FROM_MOUSE = TouchID{ .id = C.SDL_MOUSE_TOUCHID };
    pub const VIRTUAL_FROM_PEN = TouchID{ .id = C.SDL_PEN_TOUCHID };

    pub fn get_all() Error!OwnedArray(TouchID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetTouchDevices(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_name(id: TouchID) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetTouchDeviceName(id.id));
    }
    pub fn get_type(id: TouchID) TouchDeviceType {
        return TouchDeviceType.from_c(C.SDL_GetTouchDeviceType(id.id));
    }
    pub fn get_fingers(id: TouchID) Error!FingerList {
        var count: c_int = 0;
        const ptr = C.SDL_GetTouchFingers(id.id, &count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .list = @ptrCast(ptr), .len = @intCast(count) };
    }
};

pub const FingerID = extern struct {
    id: u64 = 0,
};

pub const PenInputFlags = Flags(enum(u32) {
    DOWN = C.SDL_PEN_INPUT_DOWN,
    BUTTON_1 = C.SDL_PEN_INPUT_BUTTON_1,
    BUTTON_2 = C.SDL_PEN_INPUT_BUTTON_2,
    BUTTON_3 = C.SDL_PEN_INPUT_BUTTON_3,
    BUTTON_4 = C.SDL_PEN_INPUT_BUTTON_4,
    BUTTON_5 = C.SDL_PEN_INPUT_BUTTON_5,
    ERASER_TIP = C.SDL_PEN_INPUT_ERASER_TIP,
    _,
}, enum(u32) { NONE });

pub const Mouse = struct {
    pub const State = struct {
        position: Vec2f,
        buttons: MouseButtonFlags,
    };

    pub fn is_connected() bool {
        return C.SDL_HasMouse();
    }
    pub fn get_all() Error!OwnedArray(MouseID) {
        var count: c_int = 0;
        const ptr = C.SDL_GetMice(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .ptr = @ptrCast(ptr), .len = @intCast(count) };
    }
    pub fn get_focus() ?*Window {
        return @ptrCast(C.SDL_GetMouseFocus());
    }
    pub fn get_state() State {
        var pos = Vec2f{};
        const buttons = C.SDL_GetMouseState(&pos.x, &pos.y);
        return .{ .position = pos, .buttons = MouseButtonFlags.from_raw(buttons) };
    }
    pub fn get_global_state() State {
        var pos = Vec2f{};
        const buttons = C.SDL_GetGlobalMouseState(&pos.x, &pos.y);
        return .{ .position = pos, .buttons = MouseButtonFlags.from_raw(buttons) };
    }
    pub fn get_relative_state() State {
        var delta = Vec2f{};
        const buttons = C.SDL_GetRelativeMouseState(&delta.x, &delta.y);
        return .{ .position = delta, .buttons = MouseButtonFlags.from_raw(buttons) };
    }
    pub fn warp_global(position: Vec2f) Error!void {
        return ok_or_fail_err(C.SDL_WarpMouseGlobal(position.x, position.y));
    }
    pub fn capture(enabled: bool) Error!void {
        return ok_or_fail_err(C.SDL_CaptureMouse(enabled));
    }

    pub fn set_relative_transform(callback: ?*const MouseMotionTransformCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_SetRelativeMouseTransform(@ptrCast(callback), userdata));
    }
};

pub const PenAxis = enum(C.SDL_PenAxis) {
    PRESSURE = C.SDL_PEN_AXIS_PRESSURE,
    X_TILT = C.SDL_PEN_AXIS_XTILT,
    Y_TILT = C.SDL_PEN_AXIS_YTILT,
    DISTANCE = C.SDL_PEN_AXIS_DISTANCE,
    ROTATION = C.SDL_PEN_AXIS_ROTATION,
    SLIDER = C.SDL_PEN_AXIS_SLIDER,
    TANGENTIAL_PRESSURE = C.SDL_PEN_AXIS_TANGENTIAL_PRESSURE,

    pub const AXIS_COUNT: c_uint = C.SDL_PEN_AXIS_COUNT;

    pub const to_c = c_enum_conversions(PenAxis, C.SDL_PenAxis).to_c;
    pub const from_c = c_enum_conversions(PenAxis, C.SDL_PenAxis).from_c;
};

pub const MouseWheelDirection = enum(C.SDL_MouseWheelDirection) {
    NORMAL = C.SDL_MOUSEWHEEL_NORMAL,
    FLIPPED = C.SDL_MOUSEWHEEL_FLIPPED,

    pub const to_c = c_enum_conversions(MouseWheelDirection, C.SDL_MouseWheelDirection).to_c;
    pub const from_c = c_enum_conversions(MouseWheelDirection, C.SDL_MouseWheelDirection).from_c;
};

pub const PowerState = enum(c_int) {
    ERROR = C.SDL_POWERSTATE_ERROR,
    UNKNOWN = C.SDL_POWERSTATE_UNKNOWN,
    ON_BATTERY = C.SDL_POWERSTATE_ON_BATTERY,
    NO_BATTERY = C.SDL_POWERSTATE_NO_BATTERY,
    CHARGING = C.SDL_POWERSTATE_CHARGING,
    CHARGED = C.SDL_POWERSTATE_CHARGED,

    pub const to_c = c_enum_conversions(PowerState, c_int).to_c;
    pub const from_c = c_enum_conversions(PowerState, c_int).from_c;

    pub fn get_info() PowerInfoWithTime {
        var seconds: c_int = 0;
        var percent: c_int = 0;
        const state = C.SDL_GetPowerInfo(&seconds, &percent);
        return .{ .state = PowerState.from_c(state), .percent = percent, .time_left = seconds };
    }
};

pub const EventAction = enum(C.SDL_EventAction) {
    ADD_EVENT = C.SDL_ADDEVENT,
    PEEK_EVENT = C.SDL_PEEKEVENT,
    GET_EVENT = C.SDL_GETEVENT,

    pub const to_c = c_enum_conversions(EventAction, C.SDL_EventAction).to_c;
    pub const from_c = c_enum_conversions(EventAction, C.SDL_EventAction).from_c;
};

pub const EventType = enum(C.SDL_EventType) {
    NONE = 0,
    QUIT = C.SDL_EVENT_QUIT,
    TERMINATING = C.SDL_EVENT_TERMINATING,
    LOW_MEMORY = C.SDL_EVENT_LOW_MEMORY,
    WILL_ENTER_BACKGROUND = C.SDL_EVENT_WILL_ENTER_BACKGROUND,
    DID_ENTER_BACKGROUND = C.SDL_EVENT_DID_ENTER_BACKGROUND,
    WILL_ENTER_FOREGROUND = C.SDL_EVENT_WILL_ENTER_FOREGROUND,
    DID_ENTER_FOREGROUND = C.SDL_EVENT_DID_ENTER_FOREGROUND,
    LOCALE_CHANGED = C.SDL_EVENT_LOCALE_CHANGED,
    SYSTEM_THEME_CHANGED = C.SDL_EVENT_SYSTEM_THEME_CHANGED,
    DISPLAY_ORIENTATION = C.SDL_EVENT_DISPLAY_ORIENTATION,
    DISPLAY_ADDED = C.SDL_EVENT_DISPLAY_ADDED,
    DISPLAY_REMOVED = C.SDL_EVENT_DISPLAY_REMOVED,
    DISPLAY_MOVED = C.SDL_EVENT_DISPLAY_MOVED,
    DISPLAY_DESKTOP_MODE_CHANGED = C.SDL_EVENT_DISPLAY_DESKTOP_MODE_CHANGED,
    DISPLAY_CURRENT_MODE_CHANGED = C.SDL_EVENT_DISPLAY_CURRENT_MODE_CHANGED,
    DISPLAY_CONTENT_SCALE_CHANGED = C.SDL_EVENT_DISPLAY_CONTENT_SCALE_CHANGED,
    WINDOW_SHOWN = C.SDL_EVENT_WINDOW_SHOWN,
    WINDOW_HIDDEN = C.SDL_EVENT_WINDOW_HIDDEN,
    WINDOW_EXPOSED = C.SDL_EVENT_WINDOW_EXPOSED,
    WINDOW_MOVED = C.SDL_EVENT_WINDOW_MOVED,
    WINDOW_RESIZED = C.SDL_EVENT_WINDOW_RESIZED,
    WINDOW_PIXEL_SIZE_CHANGED = C.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED,
    WINDOW_METAL_VIEW_RESIZED = C.SDL_EVENT_WINDOW_METAL_VIEW_RESIZED,
    WINDOW_MINIMIZED = C.SDL_EVENT_WINDOW_MINIMIZED,
    WINDOW_MAXIMIZED = C.SDL_EVENT_WINDOW_MAXIMIZED,
    WINDOW_RESTORED = C.SDL_EVENT_WINDOW_RESTORED,
    WINDOW_MOUSE_ENTER = C.SDL_EVENT_WINDOW_MOUSE_ENTER,
    WINDOW_MOUSE_LEAVE = C.SDL_EVENT_WINDOW_MOUSE_LEAVE,
    WINDOW_FOCUS_GAINED = C.SDL_EVENT_WINDOW_FOCUS_GAINED,
    WINDOW_FOCUS_LOST = C.SDL_EVENT_WINDOW_FOCUS_LOST,
    WINDOW_CLOSE_REQUESTED = C.SDL_EVENT_WINDOW_CLOSE_REQUESTED,
    WINDOW_HIT_TEST = C.SDL_EVENT_WINDOW_HIT_TEST,
    WINDOW_ICCPROF_CHANGED = C.SDL_EVENT_WINDOW_ICCPROF_CHANGED,
    WINDOW_DISPLAY_CHANGED = C.SDL_EVENT_WINDOW_DISPLAY_CHANGED,
    WINDOW_DISPLAY_SCALE_CHANGED = C.SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED,
    WINDOW_SAFE_AREA_CHANGED = C.SDL_EVENT_WINDOW_SAFE_AREA_CHANGED,
    WINDOW_OCCLUDED = C.SDL_EVENT_WINDOW_OCCLUDED,
    WINDOW_ENTER_FULLSCREEN = C.SDL_EVENT_WINDOW_ENTER_FULLSCREEN,
    WINDOW_LEAVE_FULLSCREEN = C.SDL_EVENT_WINDOW_LEAVE_FULLSCREEN,
    WINDOW_DESTROYED = C.SDL_EVENT_WINDOW_DESTROYED,
    WINDOW_HDR_STATE_CHANGED = C.SDL_EVENT_WINDOW_HDR_STATE_CHANGED,
    KEY_DOWN = C.SDL_EVENT_KEY_DOWN,
    KEY_UP = C.SDL_EVENT_KEY_UP,
    TEXT_EDITING = C.SDL_EVENT_TEXT_EDITING,
    TEXT_INPUT = C.SDL_EVENT_TEXT_INPUT,
    KEYMAP_CHANGED = C.SDL_EVENT_KEYMAP_CHANGED,
    KEYBOARD_ADDED = C.SDL_EVENT_KEYBOARD_ADDED,
    KEYBOARD_REMOVED = C.SDL_EVENT_KEYBOARD_REMOVED,
    TEXT_EDITING_CANDIDATES = C.SDL_EVENT_TEXT_EDITING_CANDIDATES,
    MOUSE_MOTION = C.SDL_EVENT_MOUSE_MOTION,
    MOUSE_BUTTON_DOWN = C.SDL_EVENT_MOUSE_BUTTON_DOWN,
    MOUSE_BUTTON_UP = C.SDL_EVENT_MOUSE_BUTTON_UP,
    MOUSE_WHEEL = C.SDL_EVENT_MOUSE_WHEEL,
    MOUSE_ADDED = C.SDL_EVENT_MOUSE_ADDED,
    MOUSE_REMOVED = C.SDL_EVENT_MOUSE_REMOVED,
    JOYSTICK_AXIS_MOTION = C.SDL_EVENT_JOYSTICK_AXIS_MOTION,
    JOYSTICK_BALL_MOTION = C.SDL_EVENT_JOYSTICK_BALL_MOTION,
    JOYSTICK_HAT_MOTION = C.SDL_EVENT_JOYSTICK_HAT_MOTION,
    JOYSTICK_BUTTON_DOWN = C.SDL_EVENT_JOYSTICK_BUTTON_DOWN,
    JOYSTICK_BUTTON_UP = C.SDL_EVENT_JOYSTICK_BUTTON_UP,
    JOYSTICK_ADDED = C.SDL_EVENT_JOYSTICK_ADDED,
    JOYSTICK_REMOVED = C.SDL_EVENT_JOYSTICK_REMOVED,
    JOYSTICK_BATTERY_UPDATED = C.SDL_EVENT_JOYSTICK_BATTERY_UPDATED,
    JOYSTICK_UPDATE_COMPLETE = C.SDL_EVENT_JOYSTICK_UPDATE_COMPLETE,
    GAMEPAD_AXIS_MOTION = C.SDL_EVENT_GAMEPAD_AXIS_MOTION,
    GAMEPAD_BUTTON_DOWN = C.SDL_EVENT_GAMEPAD_BUTTON_DOWN,
    GAMEPAD_BUTTON_UP = C.SDL_EVENT_GAMEPAD_BUTTON_UP,
    GAMEPAD_ADDED = C.SDL_EVENT_GAMEPAD_ADDED,
    GAMEPAD_REMOVED = C.SDL_EVENT_GAMEPAD_REMOVED,
    GAMEPAD_REMAPPED = C.SDL_EVENT_GAMEPAD_REMAPPED,
    GAMEPAD_TOUCHPAD_DOWN = C.SDL_EVENT_GAMEPAD_TOUCHPAD_DOWN,
    GAMEPAD_TOUCHPAD_MOTION = C.SDL_EVENT_GAMEPAD_TOUCHPAD_MOTION,
    GAMEPAD_TOUCHPAD_UP = C.SDL_EVENT_GAMEPAD_TOUCHPAD_UP,
    GAMEPAD_SENSOR_UPDATE = C.SDL_EVENT_GAMEPAD_SENSOR_UPDATE,
    GAMEPAD_UPDATE_COMPLETE = C.SDL_EVENT_GAMEPAD_UPDATE_COMPLETE,
    GAMEPAD_STEAM_HANDLE_UPDATED = C.SDL_EVENT_GAMEPAD_STEAM_HANDLE_UPDATED,
    FINGER_DOWN = C.SDL_EVENT_FINGER_DOWN,
    FINGER_UP = C.SDL_EVENT_FINGER_UP,
    FINGER_MOTION = C.SDL_EVENT_FINGER_MOTION,
    FINGER_CANCELED = C.SDL_EVENT_FINGER_CANCELED,
    CLIPBOARD_UPDATE = C.SDL_EVENT_CLIPBOARD_UPDATE,
    DROP_FILE = C.SDL_EVENT_DROP_FILE,
    DROP_TEXT = C.SDL_EVENT_DROP_TEXT,
    DROP_BEGIN = C.SDL_EVENT_DROP_BEGIN,
    DROP_COMPLETE = C.SDL_EVENT_DROP_COMPLETE,
    DROP_POSITION = C.SDL_EVENT_DROP_POSITION,
    AUDIO_DEVICE_ADDED = C.SDL_EVENT_AUDIO_DEVICE_ADDED,
    AUDIO_DEVICE_REMOVED = C.SDL_EVENT_AUDIO_DEVICE_REMOVED,
    AUDIO_DEVICE_FORMAT_CHANGED = C.SDL_EVENT_AUDIO_DEVICE_FORMAT_CHANGED,
    SENSOR_UPDATE = C.SDL_EVENT_SENSOR_UPDATE,
    PEN_PROXIMITY_IN = C.SDL_EVENT_PEN_PROXIMITY_IN,
    PEN_PROXIMITY_OUT = C.SDL_EVENT_PEN_PROXIMITY_OUT,
    PEN_DOWN = C.SDL_EVENT_PEN_DOWN,
    PEN_UP = C.SDL_EVENT_PEN_UP,
    PEN_BUTTON_DOWN = C.SDL_EVENT_PEN_BUTTON_DOWN,
    PEN_BUTTON_UP = C.SDL_EVENT_PEN_BUTTON_UP,
    PEN_MOTION = C.SDL_EVENT_PEN_MOTION,
    PEN_AXIS = C.SDL_EVENT_PEN_AXIS,
    CAMERA_DEVICE_ADDED = C.SDL_EVENT_CAMERA_DEVICE_ADDED,
    CAMERA_DEVICE_REMOVED = C.SDL_EVENT_CAMERA_DEVICE_REMOVED,
    CAMERA_DEVICE_APPROVED = C.SDL_EVENT_CAMERA_DEVICE_APPROVED,
    CAMERA_DEVICE_DENIED = C.SDL_EVENT_CAMERA_DEVICE_DENIED,
    RENDER_TARGETS_RESET = C.SDL_EVENT_RENDER_TARGETS_RESET,
    RENDER_DEVICE_RESET = C.SDL_EVENT_RENDER_DEVICE_RESET,
    RENDER_DEVICE_LOST = C.SDL_EVENT_RENDER_DEVICE_LOST,
    PRIVATE0 = C.SDL_EVENT_PRIVATE0,
    PRIVATE1 = C.SDL_EVENT_PRIVATE1,
    PRIVATE2 = C.SDL_EVENT_PRIVATE2,
    PRIVATE3 = C.SDL_EVENT_PRIVATE3,
    POLL_SENTINEL = C.SDL_EVENT_POLL_SENTINEL,
    _,

    pub const SDL_BEGIN = C.SDL_EVENT_FIRST;
    pub const DISPLAY_FIRST = C.SDL_EVENT_DISPLAY_ORIENTATION;
    pub const DISPLAY_LAST = C.SDL_EVENT_DISPLAY_CONTENT_SCALE_CHANGED;
    pub const WINDOW_FIRST = C.SDL_EVENT_WINDOW_FIRST;
    pub const WINDOW_LAST = C.SDL_EVENT_WINDOW_LAST;
    pub const SDL_END = USER_BEGIN - 1;
    pub const USER_BEGIN = C.SDL_EVENT_USER;
    pub const USER_END = C.SDL_EVENT_LAST;

    pub fn user_event_int(int: u32) EventType {
        assert(int >= USER_BEGIN and int <= USER_END);
        return @fromBackingInt(@intCast(int));
    }
    pub fn user_event(comptime E: type, val: E) EventType {
        const int = @backingInt(val);
        assert(int >= USER_BEGIN and int <= USER_END);
        return @fromBackingInt(@intCast(@as(u32, @intCast(int))));
    }

    pub const to_c = c_enum_conversions(EventType, C.SDL_EventType).to_c;
    pub const from_c = c_enum_conversions(EventType, C.SDL_EventType).from_c;
};

pub const Scancode = enum(C.SDL_Scancode) {
    UNKNOWN = C.SDL_SCANCODE_UNKNOWN,
    A = C.SDL_SCANCODE_A,
    B = C.SDL_SCANCODE_B,
    C = C.SDL_SCANCODE_C,
    D = C.SDL_SCANCODE_D,
    E = C.SDL_SCANCODE_E,
    F = C.SDL_SCANCODE_F,
    G = C.SDL_SCANCODE_G,
    H = C.SDL_SCANCODE_H,
    I = C.SDL_SCANCODE_I,
    // VERIFY: the J scancode was omitted.
    J = C.SDL_SCANCODE_J,
    K = C.SDL_SCANCODE_K,
    L = C.SDL_SCANCODE_L,
    M = C.SDL_SCANCODE_M,
    N = C.SDL_SCANCODE_N,
    O = C.SDL_SCANCODE_O,
    P = C.SDL_SCANCODE_P,
    Q = C.SDL_SCANCODE_Q,
    R = C.SDL_SCANCODE_R,
    S = C.SDL_SCANCODE_S,
    T = C.SDL_SCANCODE_T,
    U = C.SDL_SCANCODE_U,
    V = C.SDL_SCANCODE_V,
    W = C.SDL_SCANCODE_W,
    X = C.SDL_SCANCODE_X,
    Y = C.SDL_SCANCODE_Y,
    Z = C.SDL_SCANCODE_Z,
    _1 = C.SDL_SCANCODE_1,
    _2 = C.SDL_SCANCODE_2,
    _3 = C.SDL_SCANCODE_3,
    _4 = C.SDL_SCANCODE_4,
    _5 = C.SDL_SCANCODE_5,
    _6 = C.SDL_SCANCODE_6,
    _7 = C.SDL_SCANCODE_7,
    _8 = C.SDL_SCANCODE_8,
    _9 = C.SDL_SCANCODE_9,
    _0 = C.SDL_SCANCODE_0,
    RETURN = C.SDL_SCANCODE_RETURN,
    ESCAPE = C.SDL_SCANCODE_ESCAPE,
    BACKSPACE = C.SDL_SCANCODE_BACKSPACE,
    TAB = C.SDL_SCANCODE_TAB,
    SPACE = C.SDL_SCANCODE_SPACE,
    MINUS = C.SDL_SCANCODE_MINUS,
    EQUALS = C.SDL_SCANCODE_EQUALS,
    LEFTBRACKET = C.SDL_SCANCODE_LEFTBRACKET,
    RIGHTBRACKET = C.SDL_SCANCODE_RIGHTBRACKET,
    BACKSLASH = C.SDL_SCANCODE_BACKSLASH,
    NONUSHASH = C.SDL_SCANCODE_NONUSHASH,
    SEMICOLON = C.SDL_SCANCODE_SEMICOLON,
    APOSTROPHE = C.SDL_SCANCODE_APOSTROPHE,
    GRAVE = C.SDL_SCANCODE_GRAVE,
    COMMA = C.SDL_SCANCODE_COMMA,
    PERIOD = C.SDL_SCANCODE_PERIOD,
    SLASH = C.SDL_SCANCODE_SLASH,
    CAPSLOCK = C.SDL_SCANCODE_CAPSLOCK,
    F1 = C.SDL_SCANCODE_F1,
    F2 = C.SDL_SCANCODE_F2,
    F3 = C.SDL_SCANCODE_F3,
    F4 = C.SDL_SCANCODE_F4,
    F5 = C.SDL_SCANCODE_F5,
    F6 = C.SDL_SCANCODE_F6,
    F7 = C.SDL_SCANCODE_F7,
    F8 = C.SDL_SCANCODE_F8,
    F9 = C.SDL_SCANCODE_F9,
    F10 = C.SDL_SCANCODE_F10,
    F11 = C.SDL_SCANCODE_F11,
    F12 = C.SDL_SCANCODE_F12,
    PRINTSCREEN = C.SDL_SCANCODE_PRINTSCREEN,
    SCROLLLOCK = C.SDL_SCANCODE_SCROLLLOCK,
    PAUSE = C.SDL_SCANCODE_PAUSE,
    INSERT = C.SDL_SCANCODE_INSERT,
    HOME = C.SDL_SCANCODE_HOME,
    PAGEUP = C.SDL_SCANCODE_PAGEUP,
    DELETE = C.SDL_SCANCODE_DELETE,
    END = C.SDL_SCANCODE_END,
    PAGEDOWN = C.SDL_SCANCODE_PAGEDOWN,
    RIGHT = C.SDL_SCANCODE_RIGHT,
    LEFT = C.SDL_SCANCODE_LEFT,
    DOWN = C.SDL_SCANCODE_DOWN,
    UP = C.SDL_SCANCODE_UP,
    NUMLOCKCLEAR = C.SDL_SCANCODE_NUMLOCKCLEAR,
    KP_DIVIDE = C.SDL_SCANCODE_KP_DIVIDE,
    KP_MULTIPLY = C.SDL_SCANCODE_KP_MULTIPLY,
    KP_MINUS = C.SDL_SCANCODE_KP_MINUS,
    KP_PLUS = C.SDL_SCANCODE_KP_PLUS,
    KP_ENTER = C.SDL_SCANCODE_KP_ENTER,
    KP_1 = C.SDL_SCANCODE_KP_1,
    KP_2 = C.SDL_SCANCODE_KP_2,
    KP_3 = C.SDL_SCANCODE_KP_3,
    KP_4 = C.SDL_SCANCODE_KP_4,
    KP_5 = C.SDL_SCANCODE_KP_5,
    KP_6 = C.SDL_SCANCODE_KP_6,
    KP_7 = C.SDL_SCANCODE_KP_7,
    KP_8 = C.SDL_SCANCODE_KP_8,
    KP_9 = C.SDL_SCANCODE_KP_9,
    KP_0 = C.SDL_SCANCODE_KP_0,
    KP_PERIOD = C.SDL_SCANCODE_KP_PERIOD,
    NONUSBACKSLASH = C.SDL_SCANCODE_NONUSBACKSLASH,
    APPLICATION = C.SDL_SCANCODE_APPLICATION,
    POWER = C.SDL_SCANCODE_POWER,
    KP_EQUALS = C.SDL_SCANCODE_KP_EQUALS,
    F13 = C.SDL_SCANCODE_F13,
    F14 = C.SDL_SCANCODE_F14,
    F15 = C.SDL_SCANCODE_F15,
    F16 = C.SDL_SCANCODE_F16,
    F17 = C.SDL_SCANCODE_F17,
    F18 = C.SDL_SCANCODE_F18,
    F19 = C.SDL_SCANCODE_F19,
    F20 = C.SDL_SCANCODE_F20,
    F21 = C.SDL_SCANCODE_F21,
    F22 = C.SDL_SCANCODE_F22,
    F23 = C.SDL_SCANCODE_F23,
    F24 = C.SDL_SCANCODE_F24,
    EXECUTE = C.SDL_SCANCODE_EXECUTE,
    HELP = C.SDL_SCANCODE_HELP,
    MENU = C.SDL_SCANCODE_MENU,
    SELECT = C.SDL_SCANCODE_SELECT,
    STOP = C.SDL_SCANCODE_STOP,
    AGAIN = C.SDL_SCANCODE_AGAIN,
    UNDO = C.SDL_SCANCODE_UNDO,
    CUT = C.SDL_SCANCODE_CUT,
    COPY = C.SDL_SCANCODE_COPY,
    PASTE = C.SDL_SCANCODE_PASTE,
    FIND = C.SDL_SCANCODE_FIND,
    MUTE = C.SDL_SCANCODE_MUTE,
    VOLUMEUP = C.SDL_SCANCODE_VOLUMEUP,
    VOLUMEDOWN = C.SDL_SCANCODE_VOLUMEDOWN,
    KP_COMMA = C.SDL_SCANCODE_KP_COMMA,
    KP_EQUALSAS400 = C.SDL_SCANCODE_KP_EQUALSAS400,
    INTERNATIONAL1 = C.SDL_SCANCODE_INTERNATIONAL1,
    INTERNATIONAL2 = C.SDL_SCANCODE_INTERNATIONAL2,
    INTERNATIONAL3 = C.SDL_SCANCODE_INTERNATIONAL3,
    INTERNATIONAL4 = C.SDL_SCANCODE_INTERNATIONAL4,
    INTERNATIONAL5 = C.SDL_SCANCODE_INTERNATIONAL5,
    INTERNATIONAL6 = C.SDL_SCANCODE_INTERNATIONAL6,
    INTERNATIONAL7 = C.SDL_SCANCODE_INTERNATIONAL7,
    INTERNATIONAL8 = C.SDL_SCANCODE_INTERNATIONAL8,
    INTERNATIONAL9 = C.SDL_SCANCODE_INTERNATIONAL9,
    LANG1 = C.SDL_SCANCODE_LANG1,
    LANG2 = C.SDL_SCANCODE_LANG2,
    LANG3 = C.SDL_SCANCODE_LANG3,
    LANG4 = C.SDL_SCANCODE_LANG4,
    LANG5 = C.SDL_SCANCODE_LANG5,
    LANG6 = C.SDL_SCANCODE_LANG6,
    LANG7 = C.SDL_SCANCODE_LANG7,
    LANG8 = C.SDL_SCANCODE_LANG8,
    LANG9 = C.SDL_SCANCODE_LANG9,
    ALTERASE = C.SDL_SCANCODE_ALTERASE,
    SYSREQ = C.SDL_SCANCODE_SYSREQ,
    CANCEL = C.SDL_SCANCODE_CANCEL,
    CLEAR = C.SDL_SCANCODE_CLEAR,
    PRIOR = C.SDL_SCANCODE_PRIOR,
    RETURN2 = C.SDL_SCANCODE_RETURN2,
    SEPARATOR = C.SDL_SCANCODE_SEPARATOR,
    OUT = C.SDL_SCANCODE_OUT,
    OPER = C.SDL_SCANCODE_OPER,
    CLEARAGAIN = C.SDL_SCANCODE_CLEARAGAIN,
    CRSEL = C.SDL_SCANCODE_CRSEL,
    EXSEL = C.SDL_SCANCODE_EXSEL,
    KP_00 = C.SDL_SCANCODE_KP_00,
    KP_000 = C.SDL_SCANCODE_KP_000,
    THOUSANDSSEPARATOR = C.SDL_SCANCODE_THOUSANDSSEPARATOR,
    DECIMALSEPARATOR = C.SDL_SCANCODE_DECIMALSEPARATOR,
    CURRENCYUNIT = C.SDL_SCANCODE_CURRENCYUNIT,
    CURRENCYSUBUNIT = C.SDL_SCANCODE_CURRENCYSUBUNIT,
    KP_LEFTPAREN = C.SDL_SCANCODE_KP_LEFTPAREN,
    KP_RIGHTPAREN = C.SDL_SCANCODE_KP_RIGHTPAREN,
    KP_LEFTBRACE = C.SDL_SCANCODE_KP_LEFTBRACE,
    KP_RIGHTBRACE = C.SDL_SCANCODE_KP_RIGHTBRACE,
    KP_TAB = C.SDL_SCANCODE_KP_TAB,
    KP_BACKSPACE = C.SDL_SCANCODE_KP_BACKSPACE,
    KP_A = C.SDL_SCANCODE_KP_A,
    KP_B = C.SDL_SCANCODE_KP_B,
    KP_C = C.SDL_SCANCODE_KP_C,
    KP_D = C.SDL_SCANCODE_KP_D,
    KP_E = C.SDL_SCANCODE_KP_E,
    KP_F = C.SDL_SCANCODE_KP_F,
    KP_XOR = C.SDL_SCANCODE_KP_XOR,
    KP_POWER = C.SDL_SCANCODE_KP_POWER,
    KP_PERCENT = C.SDL_SCANCODE_KP_PERCENT,
    KP_LESS = C.SDL_SCANCODE_KP_LESS,
    KP_GREATER = C.SDL_SCANCODE_KP_GREATER,
    KP_AMPERSAND = C.SDL_SCANCODE_KP_AMPERSAND,
    KP_DBLAMPERSAND = C.SDL_SCANCODE_KP_DBLAMPERSAND,
    KP_VERTICALBAR = C.SDL_SCANCODE_KP_VERTICALBAR,
    KP_DBLVERTICALBAR = C.SDL_SCANCODE_KP_DBLVERTICALBAR,
    KP_COLON = C.SDL_SCANCODE_KP_COLON,
    KP_HASH = C.SDL_SCANCODE_KP_HASH,
    KP_SPACE = C.SDL_SCANCODE_KP_SPACE,
    KP_AT = C.SDL_SCANCODE_KP_AT,
    KP_EXCLAM = C.SDL_SCANCODE_KP_EXCLAM,
    KP_MEMSTORE = C.SDL_SCANCODE_KP_MEMSTORE,
    KP_MEMRECALL = C.SDL_SCANCODE_KP_MEMRECALL,
    KP_MEMCLEAR = C.SDL_SCANCODE_KP_MEMCLEAR,
    KP_MEMADD = C.SDL_SCANCODE_KP_MEMADD,
    KP_MEMSUBTRACT = C.SDL_SCANCODE_KP_MEMSUBTRACT,
    KP_MEMMULTIPLY = C.SDL_SCANCODE_KP_MEMMULTIPLY,
    KP_MEMDIVIDE = C.SDL_SCANCODE_KP_MEMDIVIDE,
    KP_PLUSMINUS = C.SDL_SCANCODE_KP_PLUSMINUS,
    KP_CLEAR = C.SDL_SCANCODE_KP_CLEAR,
    KP_CLEARENTRY = C.SDL_SCANCODE_KP_CLEARENTRY,
    KP_BINARY = C.SDL_SCANCODE_KP_BINARY,
    KP_OCTAL = C.SDL_SCANCODE_KP_OCTAL,
    KP_DECIMAL = C.SDL_SCANCODE_KP_DECIMAL,
    KP_HEXADECIMAL = C.SDL_SCANCODE_KP_HEXADECIMAL,
    LCTRL = C.SDL_SCANCODE_LCTRL,
    LSHIFT = C.SDL_SCANCODE_LSHIFT,
    LALT = C.SDL_SCANCODE_LALT,
    LGUI = C.SDL_SCANCODE_LGUI,
    RCTRL = C.SDL_SCANCODE_RCTRL,
    RSHIFT = C.SDL_SCANCODE_RSHIFT,
    RALT = C.SDL_SCANCODE_RALT,
    RGUI = C.SDL_SCANCODE_RGUI,
    MODE = C.SDL_SCANCODE_MODE,
    SLEEP = C.SDL_SCANCODE_SLEEP,
    WAKE = C.SDL_SCANCODE_WAKE,
    CHANNEL_INCREMENT = C.SDL_SCANCODE_CHANNEL_INCREMENT,
    CHANNEL_DECREMENT = C.SDL_SCANCODE_CHANNEL_DECREMENT,
    MEDIA_PLAY = C.SDL_SCANCODE_MEDIA_PLAY,
    MEDIA_PAUSE = C.SDL_SCANCODE_MEDIA_PAUSE,
    MEDIA_RECORD = C.SDL_SCANCODE_MEDIA_RECORD,
    MEDIA_FAST_FORWARD = C.SDL_SCANCODE_MEDIA_FAST_FORWARD,
    MEDIA_REWIND = C.SDL_SCANCODE_MEDIA_REWIND,
    MEDIA_NEXT_TRACK = C.SDL_SCANCODE_MEDIA_NEXT_TRACK,
    MEDIA_PREVIOUS_TRACK = C.SDL_SCANCODE_MEDIA_PREVIOUS_TRACK,
    MEDIA_STOP = C.SDL_SCANCODE_MEDIA_STOP,
    MEDIA_EJECT = C.SDL_SCANCODE_MEDIA_EJECT,
    MEDIA_PLAY_PAUSE = C.SDL_SCANCODE_MEDIA_PLAY_PAUSE,
    MEDIA_SELECT = C.SDL_SCANCODE_MEDIA_SELECT,
    AC_NEW = C.SDL_SCANCODE_AC_NEW,
    AC_OPEN = C.SDL_SCANCODE_AC_OPEN,
    AC_CLOSE = C.SDL_SCANCODE_AC_CLOSE,
    AC_EXIT = C.SDL_SCANCODE_AC_EXIT,
    AC_SAVE = C.SDL_SCANCODE_AC_SAVE,
    AC_PRINT = C.SDL_SCANCODE_AC_PRINT,
    AC_PROPERTIES = C.SDL_SCANCODE_AC_PROPERTIES,
    AC_SEARCH = C.SDL_SCANCODE_AC_SEARCH,
    AC_HOME = C.SDL_SCANCODE_AC_HOME,
    AC_BACK = C.SDL_SCANCODE_AC_BACK,
    AC_FORWARD = C.SDL_SCANCODE_AC_FORWARD,
    AC_STOP = C.SDL_SCANCODE_AC_STOP,
    AC_REFRESH = C.SDL_SCANCODE_AC_REFRESH,
    AC_BOOKMARKS = C.SDL_SCANCODE_AC_BOOKMARKS,
    SOFTLEFT = C.SDL_SCANCODE_SOFTLEFT,
    SOFTRIGHT = C.SDL_SCANCODE_SOFTRIGHT,
    CALL = C.SDL_SCANCODE_CALL,
    ENDCALL = C.SDL_SCANCODE_ENDCALL,
    _,

    pub const RESERVED = C.SDL_SCANCODE_RESERVED;
    pub const COUNT = C.SDL_SCANCODE_COUNT;

    pub const to_c = c_enum_conversions(Scancode, C.SDL_Scancode).to_c;
    pub const from_c = c_enum_conversions(Scancode, C.SDL_Scancode).from_c;

    pub fn to_key(self: Scancode, mod_state: Keymod, key_event: bool) Keycode {
        return Keycode.from_c(C.SDL_GetKeyFromScancode(self.to_c(), mod_state.raw, key_event));
    }
    pub fn set_name(self: Scancode, new_name: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetScancodeName(self.to_c(), new_name.ptr));
    }
    pub fn name(self: Scancode) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetScancodeName(self.to_c()));
    }
};

pub const Keycode = enum(C.SDL_Keycode) {
    UNKNOWN = C.SDLK_UNKNOWN,
    RETURN = C.SDLK_RETURN,
    ESCAPE = C.SDLK_ESCAPE,
    BACKSPACE = C.SDLK_BACKSPACE,
    TAB = C.SDLK_TAB,
    SPACE = C.SDLK_SPACE,
    EXCLAIM = C.SDLK_EXCLAIM,
    DBLAPOSTROPHE = C.SDLK_DBLAPOSTROPHE,
    HASH = C.SDLK_HASH,
    DOLLAR = C.SDLK_DOLLAR,
    PERCENT = C.SDLK_PERCENT,
    AMPERSAND = C.SDLK_AMPERSAND,
    APOSTROPHE = C.SDLK_APOSTROPHE,
    LEFTPAREN = C.SDLK_LEFTPAREN,
    RIGHTPAREN = C.SDLK_RIGHTPAREN,
    ASTERISK = C.SDLK_ASTERISK,
    PLUS = C.SDLK_PLUS,
    COMMA = C.SDLK_COMMA,
    MINUS = C.SDLK_MINUS,
    PERIOD = C.SDLK_PERIOD,
    SLASH = C.SDLK_SLASH,
    _0 = C.SDLK_0,
    _1 = C.SDLK_1,
    _2 = C.SDLK_2,
    _3 = C.SDLK_3,
    _4 = C.SDLK_4,
    _5 = C.SDLK_5,
    _6 = C.SDLK_6,
    _7 = C.SDLK_7,
    _8 = C.SDLK_8,
    _9 = C.SDLK_9,
    COLON = C.SDLK_COLON,
    SEMICOLON = C.SDLK_SEMICOLON,
    LESS = C.SDLK_LESS,
    EQUALS = C.SDLK_EQUALS,
    GREATER = C.SDLK_GREATER,
    QUESTION = C.SDLK_QUESTION,
    AT = C.SDLK_AT,
    LEFTBRACKET = C.SDLK_LEFTBRACKET,
    BACKSLASH = C.SDLK_BACKSLASH,
    RIGHTBRACKET = C.SDLK_RIGHTBRACKET,
    CARET = C.SDLK_CARET,
    UNDERSCORE = C.SDLK_UNDERSCORE,
    GRAVE = C.SDLK_GRAVE,
    A = C.SDLK_A,
    B = C.SDLK_B,
    C = C.SDLK_C,
    D = C.SDLK_D,
    E = C.SDLK_E,
    F = C.SDLK_F,
    G = C.SDLK_G,
    H = C.SDLK_H,
    I = C.SDLK_I,
    J = C.SDLK_J,
    K = C.SDLK_K,
    L = C.SDLK_L,
    M = C.SDLK_M,
    N = C.SDLK_N,
    O = C.SDLK_O,
    P = C.SDLK_P,
    Q = C.SDLK_Q,
    R = C.SDLK_R,
    S = C.SDLK_S,
    T = C.SDLK_T,
    U = C.SDLK_U,
    V = C.SDLK_V,
    W = C.SDLK_W,
    X = C.SDLK_X,
    Y = C.SDLK_Y,
    Z = C.SDLK_Z,
    LEFTBRACE = C.SDLK_LEFTBRACE,
    PIPE = C.SDLK_PIPE,
    RIGHTBRACE = C.SDLK_RIGHTBRACE,
    TILDE = C.SDLK_TILDE,
    DELETE = C.SDLK_DELETE,
    PLUSMINUS = C.SDLK_PLUSMINUS,
    CAPSLOCK = C.SDLK_CAPSLOCK,
    F1 = C.SDLK_F1,
    F2 = C.SDLK_F2,
    F3 = C.SDLK_F3,
    F4 = C.SDLK_F4,
    F5 = C.SDLK_F5,
    F6 = C.SDLK_F6,
    F7 = C.SDLK_F7,
    F8 = C.SDLK_F8,
    F9 = C.SDLK_F9,
    F10 = C.SDLK_F10,
    F11 = C.SDLK_F11,
    F12 = C.SDLK_F12,
    PRINTSCREEN = C.SDLK_PRINTSCREEN,
    SCROLLLOCK = C.SDLK_SCROLLLOCK,
    PAUSE = C.SDLK_PAUSE,
    INSERT = C.SDLK_INSERT,
    HOME = C.SDLK_HOME,
    PAGEUP = C.SDLK_PAGEUP,
    END = C.SDLK_END,
    PAGEDOWN = C.SDLK_PAGEDOWN,
    RIGHT = C.SDLK_RIGHT,
    LEFT = C.SDLK_LEFT,
    DOWN = C.SDLK_DOWN,
    UP = C.SDLK_UP,
    NUMLOCKCLEAR = C.SDLK_NUMLOCKCLEAR,
    KP_DIVIDE = C.SDLK_KP_DIVIDE,
    KP_MULTIPLY = C.SDLK_KP_MULTIPLY,
    KP_MINUS = C.SDLK_KP_MINUS,
    KP_PLUS = C.SDLK_KP_PLUS,
    KP_ENTER = C.SDLK_KP_ENTER,
    KP_1 = C.SDLK_KP_1,
    KP_2 = C.SDLK_KP_2,
    KP_3 = C.SDLK_KP_3,
    KP_4 = C.SDLK_KP_4,
    KP_5 = C.SDLK_KP_5,
    KP_6 = C.SDLK_KP_6,
    KP_7 = C.SDLK_KP_7,
    KP_8 = C.SDLK_KP_8,
    KP_9 = C.SDLK_KP_9,
    KP_0 = C.SDLK_KP_0,
    KP_PERIOD = C.SDLK_KP_PERIOD,
    APPLICATION = C.SDLK_APPLICATION,
    POWER = C.SDLK_POWER,
    KP_EQUALS = C.SDLK_KP_EQUALS,
    F13 = C.SDLK_F13,
    F14 = C.SDLK_F14,
    F15 = C.SDLK_F15,
    F16 = C.SDLK_F16,
    F17 = C.SDLK_F17,
    F18 = C.SDLK_F18,
    F19 = C.SDLK_F19,
    F20 = C.SDLK_F20,
    F21 = C.SDLK_F21,
    F22 = C.SDLK_F22,
    F23 = C.SDLK_F23,
    F24 = C.SDLK_F24,
    EXECUTE = C.SDLK_EXECUTE,
    HELP = C.SDLK_HELP,
    MENU = C.SDLK_MENU,
    SELECT = C.SDLK_SELECT,
    STOP = C.SDLK_STOP,
    AGAIN = C.SDLK_AGAIN,
    UNDO = C.SDLK_UNDO,
    CUT = C.SDLK_CUT,
    COPY = C.SDLK_COPY,
    PASTE = C.SDLK_PASTE,
    FIND = C.SDLK_FIND,
    MUTE = C.SDLK_MUTE,
    VOLUMEUP = C.SDLK_VOLUMEUP,
    VOLUMEDOWN = C.SDLK_VOLUMEDOWN,
    KP_COMMA = C.SDLK_KP_COMMA,
    KP_EQUALSAS400 = C.SDLK_KP_EQUALSAS400,
    ALTERASE = C.SDLK_ALTERASE,
    SYSREQ = C.SDLK_SYSREQ,
    CANCEL = C.SDLK_CANCEL,
    CLEAR = C.SDLK_CLEAR,
    PRIOR = C.SDLK_PRIOR,
    RETURN2 = C.SDLK_RETURN2,
    SEPARATOR = C.SDLK_SEPARATOR,
    OUT = C.SDLK_OUT,
    OPER = C.SDLK_OPER,
    CLEARAGAIN = C.SDLK_CLEARAGAIN,
    CRSEL = C.SDLK_CRSEL,
    EXSEL = C.SDLK_EXSEL,
    KP_00 = C.SDLK_KP_00,
    KP_000 = C.SDLK_KP_000,
    THOUSANDSSEPARATOR = C.SDLK_THOUSANDSSEPARATOR,
    DECIMALSEPARATOR = C.SDLK_DECIMALSEPARATOR,
    CURRENCYUNIT = C.SDLK_CURRENCYUNIT,
    CURRENCYSUBUNIT = C.SDLK_CURRENCYSUBUNIT,
    KP_LEFTPAREN = C.SDLK_KP_LEFTPAREN,
    KP_RIGHTPAREN = C.SDLK_KP_RIGHTPAREN,
    KP_LEFTBRACE = C.SDLK_KP_LEFTBRACE,
    KP_RIGHTBRACE = C.SDLK_KP_RIGHTBRACE,
    KP_TAB = C.SDLK_KP_TAB,
    KP_BACKSPACE = C.SDLK_KP_BACKSPACE,
    KP_A = C.SDLK_KP_A,
    KP_B = C.SDLK_KP_B,
    KP_C = C.SDLK_KP_C,
    KP_D = C.SDLK_KP_D,
    KP_E = C.SDLK_KP_E,
    KP_F = C.SDLK_KP_F,
    KP_XOR = C.SDLK_KP_XOR,
    KP_POWER = C.SDLK_KP_POWER,
    KP_PERCENT = C.SDLK_KP_PERCENT,
    KP_LESS = C.SDLK_KP_LESS,
    KP_GREATER = C.SDLK_KP_GREATER,
    KP_AMPERSAND = C.SDLK_KP_AMPERSAND,
    KP_DBLAMPERSAND = C.SDLK_KP_DBLAMPERSAND,
    KP_VERTICALBAR = C.SDLK_KP_VERTICALBAR,
    KP_DBLVERTICALBAR = C.SDLK_KP_DBLVERTICALBAR,
    KP_COLON = C.SDLK_KP_COLON,
    KP_HASH = C.SDLK_KP_HASH,
    KP_SPACE = C.SDLK_KP_SPACE,
    KP_AT = C.SDLK_KP_AT,
    KP_EXCLAM = C.SDLK_KP_EXCLAM,
    KP_MEMSTORE = C.SDLK_KP_MEMSTORE,
    KP_MEMRECALL = C.SDLK_KP_MEMRECALL,
    KP_MEMCLEAR = C.SDLK_KP_MEMCLEAR,
    KP_MEMADD = C.SDLK_KP_MEMADD,
    KP_MEMSUBTRACT = C.SDLK_KP_MEMSUBTRACT,
    KP_MEMMULTIPLY = C.SDLK_KP_MEMMULTIPLY,
    KP_MEMDIVIDE = C.SDLK_KP_MEMDIVIDE,
    KP_PLUSMINUS = C.SDLK_KP_PLUSMINUS,
    KP_CLEAR = C.SDLK_KP_CLEAR,
    KP_CLEARENTRY = C.SDLK_KP_CLEARENTRY,
    KP_BINARY = C.SDLK_KP_BINARY,
    KP_OCTAL = C.SDLK_KP_OCTAL,
    KP_DECIMAL = C.SDLK_KP_DECIMAL,
    KP_HEXADECIMAL = C.SDLK_KP_HEXADECIMAL,
    LCTRL = C.SDLK_LCTRL,
    LSHIFT = C.SDLK_LSHIFT,
    LALT = C.SDLK_LALT,
    LGUI = C.SDLK_LGUI,
    RCTRL = C.SDLK_RCTRL,
    RSHIFT = C.SDLK_RSHIFT,
    RALT = C.SDLK_RALT,
    RGUI = C.SDLK_RGUI,
    MODE = C.SDLK_MODE,
    SLEEP = C.SDLK_SLEEP,
    WAKE = C.SDLK_WAKE,
    CHANNEL_INCREMENT = C.SDLK_CHANNEL_INCREMENT,
    CHANNEL_DECREMENT = C.SDLK_CHANNEL_DECREMENT,
    MEDIA_PLAY = C.SDLK_MEDIA_PLAY,
    MEDIA_PAUSE = C.SDLK_MEDIA_PAUSE,
    MEDIA_RECORD = C.SDLK_MEDIA_RECORD,
    MEDIA_FAST_FORWARD = C.SDLK_MEDIA_FAST_FORWARD,
    MEDIA_REWIND = C.SDLK_MEDIA_REWIND,
    MEDIA_NEXT_TRACK = C.SDLK_MEDIA_NEXT_TRACK,
    MEDIA_PREVIOUS_TRACK = C.SDLK_MEDIA_PREVIOUS_TRACK,
    MEDIA_STOP = C.SDLK_MEDIA_STOP,
    MEDIA_EJECT = C.SDLK_MEDIA_EJECT,
    MEDIA_PLAY_PAUSE = C.SDLK_MEDIA_PLAY_PAUSE,
    MEDIA_SELECT = C.SDLK_MEDIA_SELECT,
    AC_NEW = C.SDLK_AC_NEW,
    AC_OPEN = C.SDLK_AC_OPEN,
    AC_CLOSE = C.SDLK_AC_CLOSE,
    AC_EXIT = C.SDLK_AC_EXIT,
    AC_SAVE = C.SDLK_AC_SAVE,
    AC_PRINT = C.SDLK_AC_PRINT,
    AC_PROPERTIES = C.SDLK_AC_PROPERTIES,
    AC_SEARCH = C.SDLK_AC_SEARCH,
    AC_HOME = C.SDLK_AC_HOME,
    AC_BACK = C.SDLK_AC_BACK,
    AC_FORWARD = C.SDLK_AC_FORWARD,
    AC_STOP = C.SDLK_AC_STOP,
    AC_REFRESH = C.SDLK_AC_REFRESH,
    AC_BOOKMARKS = C.SDLK_AC_BOOKMARKS,
    SOFTLEFT = C.SDLK_SOFTLEFT,
    SOFTRIGHT = C.SDLK_SOFTRIGHT,
    CALL = C.SDLK_CALL,
    ENDCALL = C.SDLK_ENDCALL,
    LEFT_TAB = C.SDLK_LEFT_TAB,
    LEVEL5_SHIFT = C.SDLK_LEVEL5_SHIFT,
    MULTI_KEY_COMPOSE = C.SDLK_MULTI_KEY_COMPOSE,
    LMETA = C.SDLK_LMETA,
    RMETA = C.SDLK_RMETA,
    LHYPER = C.SDLK_LHYPER,
    RHYPER = C.SDLK_RHYPER,

    pub const to_c = c_enum_conversions(Keycode, C.SDL_Keycode).to_c;
    pub const from_c = c_enum_conversions(Keycode, C.SDL_Keycode).from_c;

    pub fn to_scancode(self: Keycode, mod_state: ?*Keymod) Scancode {
        const mod_ptr: ?*C.SDL_Keymod = if (mod_state) |m| &m.raw else null;
        return Scancode.from_c(C.SDL_GetScancodeFromKey(self.to_c(), mod_ptr));
    }
    pub fn name(self: Keycode) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetKeyName(self.to_c()));
    }
};
pub const Keymod = Flags(enum(u16) {
    NONE = C.SDL_KMOD_NONE,
    L_SHIFT = C.SDL_KMOD_LSHIFT,
    R_SHIFT = C.SDL_KMOD_RSHIFT,
    LEVEL5_SHIFT = C.SDL_KMOD_LEVEL5,
    L_CTRL = C.SDL_KMOD_LCTRL,
    R_CTRL = C.SDL_KMOD_RCTRL,
    L_ALT = C.SDL_KMOD_LALT,
    R_ALT = C.SDL_KMOD_RALT,
    L_GUI = C.SDL_KMOD_LGUI,
    R_GUI = C.SDL_KMOD_RGUI,
    NUM_LOCK = C.SDL_KMOD_NUM,
    CAPS_LOCK = C.SDL_KMOD_CAPS,
    ALT_INPUT_MODE = C.SDL_KMOD_MODE,
    SCROLL_LOCK = C.SDL_KMOD_SCROLL,
    CTRL = C.SDL_KMOD_CTRL,
    SHIFT = C.SDL_KMOD_SHIFT,
    ALT = C.SDL_KMOD_ALT,
    GUI = C.SDL_KMOD_GUI,
}, enum(u16) {
    ANY_CTRL = C.SDL_KMOD_CTRL,
    ANY_SHIFT = C.SDL_KMOD_SHIFT,
    ANY_ALT = C.SDL_KMOD_ALT,
    ANY_GUI = C.SDL_KMOD_GUI,
});

pub const Meta = struct {
    pub fn runtime_version() c_int {
        return C.SDL_GetVersion();
    }
    pub fn runtime_revision() [*:0]const u8 {
        return C.SDL_GetRevision();
    }
    pub const BUILD_MAJOR_VERSION = C.SDL_MAJOR_VERSION;
    pub const BUILD_MINOR_VERSION = C.SDL_MINOR_VERSION;
    pub const BUILD_MICRO_VERSION = C.SDL_MICRO_VERSION;
    pub const BUILD_VERSION = C.SDL_VERSION;
    pub const BUILD_REVISION = C.SDL_REVISION;
    pub fn RUNTIME_MAJOR_VERSION(version: anytype) @TypeOf(std.zig.c_translation.helpers.div(version, std.zig.c_translation.helpers.promoteIntLiteral(c_int, 1000000, .decimal))) {
        return C.SDL_VERSIONNUM_MAJOR(version);
    }
    pub fn RUNTIME_MINOR_VERSION(version: anytype) @TypeOf(std.zig.c_translation.helpers.rem(std.zig.c_translation.helpers.div(version, @as(c_int, 1000)), @as(c_int, 1000))) {
        return C.SDL_VERSIONNUM_MINOR(version);
    }
    pub fn RUNTIME_MICRO_VERSION(version: anytype) @TypeOf(std.zig.c_translation.helpers.rem(version, @as(c_int, 1000))) {
        return C.SDL_VERSIONNUM_MICRO(version);
    }
    pub fn RUNTIME_VERSION(major: anytype, minor: anytype, patch: anytype) c_int {
        return C.SDL_VERSIONNUM(major, minor, patch);
    }

    pub fn version_is_at_least(major: anytype, minor: anytype, patch: anytype) bool {
        return C.SDL_VERSION_ATLEAST(major, minor, patch);
    }

    pub const SDL_REVISION = C.SDL_REVISION[0 .. C.SDL_REVISION.len - 1] ++ "https://github.com/gabe-lee/Goolib " ++ VERSION ++ ")";
};

pub const GpuCreateOptions = struct {
    shader_formats: GpuShaderFormatFlags,
    debug_mode: bool = false,
    driver_name: ?[*:0]const u8 = null,
};

pub const GpuDevice = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuDevice, C.SDL_GPUDevice).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuDevice, C.SDL_GPUDevice).from_c_ptr;

    pub fn get_num_drivers() c_int {
        return C.SDL_GetNumGPUDrivers();
    }
    pub fn get_driver_name_by_index(index: c_int) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGPUDriver(index));
    }
    pub fn device_supports_shader_formats(device_name: [*:0]const u8, shader_formats: GpuShaderFormatFlags) bool {
        return C.SDL_GPUSupportsShaderFormats(shader_formats.raw, device_name);
    }
    pub fn device_supports_properties(props: PropertiesID) bool {
        return C.SDL_GPUSupportsProperties(props.id);
    }
    pub fn create(opts: GpuCreateOptions) Error!*GpuDevice {
        return ptr_cast_or_fail_err(*GpuDevice, C.SDL_CreateGPUDevice(opts.shader_formats.raw, opts.debug_mode, opts.driver_name));
    }
    pub fn create_from_properties(props: PropertiesID) Error!*GpuDevice {
        return ptr_cast_or_fail_err(*GpuDevice, C.SDL_CreateGPUDeviceWithProperties(props.id));
    }
    pub fn destroy(self: *GpuDevice) void {
        C.SDL_DestroyGPUDevice(self.to_c_ptr());
    }
    pub fn get_driver_name(self: *GpuDevice) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetGPUDeviceDriver(self.to_c_ptr()));
    }
    pub fn get_shader_formats(self: *GpuDevice) GpuShaderFormatFlags {
        return GpuShaderFormatFlags{ .raw = C.SDL_GetGPUShaderFormats(self.to_c_ptr()) };
    }
    pub fn create_compute_pipeline(self: *GpuDevice, pipeline_info: GpuComputePipelineCreateInfo) Error!*GpuComputePipeline {
        return ptr_cast_or_null_err(*GpuComputePipeline, C.SDL_CreateGPUComputePipeline(self.to_c_ptr(), pipeline_info.to_c_ptr_const()));
    }
    pub fn create_graphics_pipeline(self: *GpuDevice, pipeline_info: GpuGraphicsPipelineCreateInfo) Error!*GpuGraphicsPipeline {
        return ptr_cast_or_null_err(*GpuGraphicsPipeline, C.SDL_CreateGPUGraphicsPipeline(self.to_c_ptr(), pipeline_info.to_c_ptr_const()));
    }
    pub fn create_texture_sampler(self: *GpuDevice, sampler_info: GpuSamplerCreateInfo) Error!*GpuTextureSampler {
        return ptr_cast_or_null_err(*GpuTextureSampler, C.SDL_CreateGPUSampler(self.to_c_ptr(), sampler_info.to_c_ptr_const()));
    }
    pub fn create_texture(self: *GpuDevice, texture_info: GpuTextureCreateInfo) Error!*GpuTexture {
        return ptr_cast_or_null_err(*GpuTexture, C.SDL_CreateGPUTexture(self.to_c_ptr(), texture_info.to_c_ptr_const()));
    }
    pub fn create_shader(self: *GpuDevice, shader_info: GpuShaderCreateInfo) Error!*GpuShader {
        return ptr_cast_or_null_err(*GpuShader, C.SDL_CreateGPUShader(self.to_c_ptr(), shader_info.to_c_ptr_const()));
    }
    pub fn create_buffer(self: *GpuDevice, buffer_info: GpuBufferCreateInfo) Error!*GpuBuffer {
        return ptr_cast_or_null_err(*GpuBuffer, C.SDL_CreateGPUBuffer(self.to_c_ptr(), buffer_info.to_c_ptr_const()));
    }
    pub fn create_transfer_buffer(self: *GpuDevice, buffer_info: GpuTransferBufferCreateInfo) Error!*GpuTransferBuffer {
        return ptr_cast_or_null_err(*GpuTransferBuffer, C.SDL_CreateGPUTransferBuffer(self.to_c_ptr(), buffer_info.to_c_ptr_const()));
    }
    pub fn set_buffer_name(self: *GpuDevice, buffer: *GpuBuffer, name: [*:0]const u8) void {
        C.SDL_SetGPUBufferName(self.to_c_ptr(), buffer.to_c_ptr(), name);
    }
    pub fn set_texture_name(self: *GpuDevice, texture: *GpuTexture, name: [*:0]const u8) void {
        C.SDL_SetGPUTextureName(self.to_c_ptr(), texture.to_c_ptr(), name);
    }
    pub fn release_texture(self: *GpuDevice, texture: *GpuTexture) void {
        C.SDL_ReleaseGPUTexture(self.to_c_ptr(), texture.to_c_ptr());
    }
    pub fn release_texture_sampler(self: *GpuDevice, sampler: *GpuTextureSampler) void {
        C.SDL_ReleaseGPUSampler(self.to_c_ptr(), sampler.to_c_ptr());
    }
    pub fn release_buffer(self: *GpuDevice, buffer: *GpuBuffer) void {
        C.SDL_ReleaseGPUBuffer(self.to_c_ptr(), buffer.to_c_ptr());
    }
    pub fn release_transfer_buffer(self: *GpuDevice, buffer: *GpuTransferBuffer) void {
        C.SDL_ReleaseGPUTransferBuffer(self.to_c_ptr(), buffer.to_c_ptr());
    }
    pub fn release_compute_pipeline(self: *GpuDevice, pipeline: *GpuComputePipeline) void {
        C.SDL_ReleaseGPUComputePipeline(self.to_c_ptr(), pipeline.to_c_ptr());
    }
    pub fn release_shader(self: *GpuDevice, shader: *GpuShader) void {
        C.SDL_ReleaseGPUShader(self.to_c_ptr(), shader.to_c_ptr());
    }
    pub fn release_graphics_pipeline(self: *GpuDevice, pipeline: *GpuGraphicsPipeline) void {
        C.SDL_ReleaseGPUGraphicsPipeline(self.to_c_ptr(), pipeline.to_c_ptr());
    }
    pub fn acquire_command_buffer(self: *GpuDevice) Error!*GpuCommandBuffer {
        return ptr_cast_or_fail_err(*GpuCommandBuffer, C.SDL_AcquireGPUCommandBuffer(self.to_c_ptr()));
    }
    pub fn map_transfer_buffer(self: *GpuDevice, buffer: *GpuTransferBuffer, cycle: bool) Error![*]u8 {
        return ptr_cast_or_fail_err([*]u8, C.SDL_MapGPUTransferBuffer(self.to_c_ptr(), buffer.to_c_ptr(), cycle));
    }
    pub fn unmap_transfer_buffer(self: *GpuDevice, buffer: *GpuTransferBuffer) void {
        C.SDL_UnmapGPUTransferBuffer(self.to_c_ptr(), buffer.to_c_ptr());
    }
    pub fn window_supports_swapchain_composition(self: *GpuDevice, window: *Window, composition: GpuSwapchainComposition) bool {
        return C.SDL_WindowSupportsGPUSwapchainComposition(self.to_c_ptr(), window.to_c_ptr(), composition.to_c());
    }
    pub fn window_supports_present_mode(self: *GpuDevice, window: *Window, mode: GpuPresentMode) bool {
        // VERIFY: this called SDL_WindowSupportsGPUSwapchainComposition with a
        // present-mode argument.
        return C.SDL_WindowSupportsGPUPresentMode(self.to_c_ptr(), window.to_c_ptr(), mode.to_c());
    }
    pub fn claim_window(self: *GpuDevice, window: *Window) Error!void {
        return ok_or_fail_err(C.SDL_ClaimWindowForGPUDevice(self.to_c_ptr(), window.to_c_ptr()));
    }
    pub fn unclaim_window(self: *GpuDevice, window: *Window) void {
        C.SDL_ReleaseWindowFromGPUDevice(self.to_c_ptr(), window.to_c_ptr());
    }
    pub fn set_swapchain_parameters(self: *GpuDevice, window: *Window, composition: GpuSwapchainComposition, present_mode: GpuPresentMode) Error!void {
        return ok_or_fail_err(C.SDL_SetGPUSwapchainParameters(self.to_c_ptr(), window.to_c_ptr(), composition.to_c(), present_mode.to_c()));
    }
    pub fn set_max_frames_in_flight(self: *GpuDevice, frames: u32) Error!void {
        return ok_or_fail_err(C.SDL_SetGPUAllowedFramesInFlight(self.to_c_ptr(), frames));
    }
    pub fn get_swapchain_texture_format(self: *GpuDevice, window: *Window) GpuTextureFormat {
        return GpuTextureFormat.from_c(C.SDL_GetGPUSwapchainTextureFormat(self.to_c_ptr(), window.to_c_ptr()));
    }
    pub fn wait_for_swapchain(self: *GpuDevice, window: *Window) Error!void {
        return ok_or_fail_err(C.SDL_WaitForGPUSwapchain(self.to_c_ptr(), window.to_c_ptr()));
    }
    pub fn wait_for_gpu_idle(self: *GpuDevice) Error!void {
        return ok_or_fail_err(C.SDL_WaitForGPUIdle(self.to_c_ptr()));
    }
    pub fn wait_for_gpu_fences(self: *GpuDevice, wait_for_all: bool, fences: []const *GpuFence) Error!void {
        return ok_or_fail_err(C.SDL_WaitForGPUFences(self.to_c_ptr(), wait_for_all, @ptrCast(@alignCast(fences.ptr)), @intCast(fences.len)));
    }
    pub fn is_fence_signaled(self: *GpuDevice, fence: *GpuFence) bool {
        return C.SDL_QueryGPUFence(self.to_c_ptr(), fence.to_c_ptr());
    }
    pub fn release_fence(self: *GpuDevice, fence: *GpuFence) void {
        return C.SDL_ReleaseGPUFence(self.to_c_ptr(), fence.to_c_ptr());
    }
    pub fn texture_supports_format(self: *GpuDevice, tex_format: GpuTextureFormat, tex_type: GpuTextureType, tex_usage: GpuTextureUsageFlags) bool {
        return C.SDL_GPUTextureSupportsFormat(self.to_c_ptr(), tex_format.to_c(), tex_type.to_c(), tex_usage.raw);
    }
    pub fn texture_supports_sample_count(self: *GpuDevice, tex_format: GpuTextureFormat, sample_count: GpuSampleCount) bool {
        // VERIFY: this called the format-support query with a sample count.
        return C.SDL_GPUTextureSupportsSampleCount(self.to_c_ptr(), tex_format.to_c(), sample_count.to_c());
    }

    pub const CreateProps = struct {
        pub const DEBUG_MODE = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN);
        pub const PREFER_LOW_POWER = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_PREFERLOWPOWER_BOOLEAN);
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_DEVICE_CREATE_NAME_STRING);
        pub const SHADERS_PRIVATE = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_PRIVATE_BOOLEAN);
        pub const SHADERS_SPIRV = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN);
        pub const SHADERS_DXBC = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_DXBC_BOOLEAN);
        pub const SHADERS_DXIL = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_DXIL_BOOLEAN);
        pub const SHADERS_MSL = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_MSL_BOOLEAN);
        pub const SHADERS_METALLIB = Property.new(.BOOLEAN, C.SDL_PROP_GPU_DEVICE_CREATE_SHADERS_METALLIB_BOOLEAN);
        pub const D3D12_SEMANTIC_NAME = Property.new(.STRING, C.SDL_PROP_GPU_DEVICE_CREATE_D3D12_SEMANTIC_NAME_STRING);
    };

    pub fn get_properties(self: *GpuDevice) PropertiesID {
        return .{ .id = C.SDL_GetGPUDeviceProperties(self.to_c_ptr()) };
    }
};

pub const GpuTransferBufferCreateInfo = extern struct {
    usage: GpuTransferBufferUsage = .UPLOAD,
    size: u32 = 0,
    props: PropertiesID = .NULL,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTransferBufferCreateInfo, C.SDL_GPUTransferBufferCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_TRANSFERBUFFER_CREATE_NAME_STRING);
    };
};

pub const GpuBufferCreateInfo = extern struct {
    usage: GpuBufferUsageFlags = .empty(),
    size: u32 = 0,
    props: PropertiesID = .NULL,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBufferCreateInfo, C.SDL_GPUBufferCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_BUFFER_CREATE_NAME_STRING);
    };
};

pub const GpuTextureCreateInfo = extern struct {
    type: GpuTextureType = ._2D,
    format: GpuTextureFormat = .INVALID,
    usage: GpuTextureUsageFlags = .empty(),
    width: u32 = 0,
    height: u32 = 0,
    layer_count_or_depth: u32 = 1,
    num_mip_levels: u32 = 0,
    sample_count: GpuSampleCount = ._1,
    props: PropertiesID = .NULL,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTextureCreateInfo, C.SDL_GPUTextureCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const D3D12_CLEAR_RED = Property.new(.FLOAT, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_R_FLOAT);
        pub const D3D12_CLEAR_GREEN = Property.new(.FLOAT, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_G_FLOAT);
        pub const D3D12_CLEAR_BLUE = Property.new(.FLOAT, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_B_FLOAT);
        pub const D3D12_CLEAR_ALPHA = Property.new(.FLOAT, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_A_FLOAT);
        pub const D3D12_CLEAR_DEPTH = Property.new(.FLOAT, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_DEPTH_FLOAT);
        pub const D3D12_CLEAR_STENCIL = Property.new(.INTEGER, C.SDL_PROP_GPU_TEXTURE_CREATE_D3D12_CLEAR_STENCIL_NUMBER);
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_TEXTURE_CREATE_NAME_STRING);
    };
};

pub const GpuShaderCreateInfo = extern struct {
    code_size: usize = 0,
    code: ?[*]const u8 = null,
    entrypoint_func: [*:0]const u8 = "",
    format: GpuShaderFormatFlags.Flag = .INVALID,
    stage: GpuShaderStage = .VERTEX,
    num_samplers: u32 = 0,
    num_storage_textures: u32 = 0,
    num_storage_buffers: u32 = 0,
    num_uniform_buffers: u32 = 0,
    props: PropertiesID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuShaderCreateInfo, C.SDL_GPUShaderCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_SHADER_CREATE_NAME_STRING);
    };
};

pub const GpuComputePipelineCreateInfo = extern struct {
    code_len: usize = 0,
    code_data: [*]const u8,
    entrypoint_func: [*:0]const u8 = "",
    format: GpuShaderFormatFlags = .{ .raw = 0 },
    num_samplers: u32 = 0,
    num_readonly_storage_textures: u32 = 0,
    num_readonly_storage_buffers: u32 = 0,
    num_readwrite_storage_textures: u32 = 0,
    num_readwrite_storage_buffers: u32 = 0,
    num_uniform_buffers: u32 = 0,
    thread_count_x: u32 = 0,
    thread_count_y: u32 = 0,
    thread_count_z: u32 = 0,
    props: PropertiesID = .NULL,

    pub const to_c_ptr = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuComputePipelineCreateInfo, C.SDL_GPUComputePipelineCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_COMPUTEPIPELINE_CREATE_NAME_STRING);
    };
};

pub const GpuGraphicsPipelineCreateInfo = extern struct {
    vertex_shader: ?*GpuShader = null,
    fragment_shader: ?*GpuShader = null,
    vertex_input_state: GpuVertexInputState = .{},
    primitive_type: GpuPrimitiveType = .TRIANGLE_LIST,
    rasterizer_state: GpuRasterizerState = .{},
    multisample_state: GpuMultisampleState = .{},
    depth_stencil_state: GpuDepthStencilState = .{},
    target_info: GpuGraphicsPipelineTargetInfo = .{},
    props: PropertiesID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuGraphicsPipelineCreateInfo, C.SDL_GPUGraphicsPipelineCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_GRAPHICSPIPELINE_CREATE_NAME_STRING);
    };
};

pub const GpuVertexInputState = extern struct {
    vertex_buffer_descriptions: ?[*]const GpuVertexBufferDescription = null,
    num_vertex_buffers: u32 = 0,
    vertex_attributes: ?[*]const GpuVertexAttribute = null,
    num_vertex_attributes: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuVertexInputState, C.SDL_GPUVertexInputState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuVertexInputState, C.SDL_GPUVertexInputState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuVertexInputState, C.SDL_GPUVertexInputState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuVertexInputState, C.SDL_GPUVertexInputState).from_c;
};

pub const GpuVertexBufferDescription = extern struct {
    slot: u32 = 0,
    stride: u32 = 0,
    input_rate: GpuVertexInputRate = .VERTEX,
    instance_step_rate: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuVertexBufferDescription, C.SDL_GPUVertexBufferDescription).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuVertexBufferDescription, C.SDL_GPUVertexBufferDescription).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuVertexBufferDescription, C.SDL_GPUVertexBufferDescription).to_c;
    pub const from_c = c_non_opaque_conversions(GpuVertexBufferDescription, C.SDL_GPUVertexBufferDescription).from_c;
};

pub const GpuVertexAttribute = extern struct {
    location: u32 = 0,
    buffer_slot: u32 = 0,
    format: GpuVertexElementFormat = .INVALID,
    offset: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuVertexAttribute, C.SDL_GPUVertexAttribute).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuVertexAttribute, C.SDL_GPUVertexAttribute).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuVertexAttribute, C.SDL_GPUVertexAttribute).to_c;
    pub const from_c = c_non_opaque_conversions(GpuVertexAttribute, C.SDL_GPUVertexAttribute).from_c;
};

pub const GpuRasterizerState = extern struct {
    fill_mode: GpuFillMode = .FILL,
    cull_mode: GpuCullMode = .NONE,
    front_face_winding: GpuFrontFaceWinding = .CCW,
    depth_bias_constant_factor: f32 = 0,
    depth_bias_clamp: f32 = 0,
    depth_bias_slope_factor: f32 = 0,
    enable_depth_bias: bool = false,
    enable_depth_clip: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuRasterizerState, C.SDL_GPURasterizerState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuRasterizerState, C.SDL_GPURasterizerState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuRasterizerState, C.SDL_GPURasterizerState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuRasterizerState, C.SDL_GPURasterizerState).from_c;
};

pub const GpuMultisampleState = extern struct {
    sample_count: GpuSampleCount = ._1,
    sample_mask: u32 = 0,
    enable_mask: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuMultisampleState, C.SDL_GPUMultisampleState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuMultisampleState, C.SDL_GPUMultisampleState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuMultisampleState, C.SDL_GPUMultisampleState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuMultisampleState, C.SDL_GPUMultisampleState).from_c;
};

pub const GpuDepthStencilState = extern struct {
    compare_op: GpuCompareOp = .INVALID,
    back_stencil_state: GpuStencilOpState = .{},
    front_stencil_state: GpuStencilOpState = .{},
    compare_mask: u8 = 0,
    write_mask: u8 = 0,
    enable_depth_test: bool = false,
    enable_depth_write: bool = false,
    enable_stencil_test: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuDepthStencilState, C.SDL_GPUDepthStencilState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuDepthStencilState, C.SDL_GPUDepthStencilState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuDepthStencilState, C.SDL_GPUDepthStencilState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuDepthStencilState, C.SDL_GPUDepthStencilState).from_c;
};

pub const GpuStencilOpState = extern struct {
    fail_op: GpuStencilOp = .INVALID,
    pass_op: GpuStencilOp = .INVALID,
    depth_fail_op: GpuStencilOp = .INVALID,
    compare_op: GpuCompareOp = .INVALID,

    pub const to_c_ptr = c_non_opaque_conversions(GpuStencilOpState, C.SDL_GPUStencilOpState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuStencilOpState, C.SDL_GPUStencilOpState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuStencilOpState, C.SDL_GPUStencilOpState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuStencilOpState, C.SDL_GPUStencilOpState).from_c;

    pub fn none_invalid(self: GpuStencilOpState) bool {
        return self.fail_op != .INVALID and self.pass_op != .INVALID and self.compare_op != .INVALID and self.depth_fail_op != .INVALID;
    }
};

pub const GpuGraphicsPipelineTargetInfo = extern struct {
    color_target_descriptions: ?[*]const GpuColorTargetDescription = null,
    num_color_targets: u32 = 0,
    depth_stencil_format: GpuTextureFormat = .INVALID,
    has_depth_stencil_target: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuGraphicsPipelineTargetInfo, C.SDL_GPUGraphicsPipelineTargetInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuGraphicsPipelineTargetInfo, C.SDL_GPUGraphicsPipelineTargetInfo).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuGraphicsPipelineTargetInfo, C.SDL_GPUGraphicsPipelineTargetInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuGraphicsPipelineTargetInfo, C.SDL_GPUGraphicsPipelineTargetInfo).from_c;
};

pub const GpuColorTargetDescription = extern struct {
    format: GpuTextureFormat = .INVALID,
    blend_state: GpuColorTargetBlendState = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GpuColorTargetDescription, C.SDL_GPUColorTargetDescription).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuColorTargetDescription, C.SDL_GPUColorTargetDescription).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuColorTargetDescription, C.SDL_GPUColorTargetDescription).to_c;
    pub const from_c = c_non_opaque_conversions(GpuColorTargetDescription, C.SDL_GPUColorTargetDescription).from_c;
};

pub const GpuColorTargetBlendState = extern struct {
    src_color_blendfactor: GpuBlendFactor = .INVALID,
    dst_color_blendfactor: GpuBlendFactor = .INVALID,
    color_blend_op: GpuBlendOp = .INVALID,
    src_alpha_blendfactor: GpuBlendFactor = .INVALID,
    dst_alpha_blendfactor: GpuBlendFactor = .INVALID,
    alpha_blend_op: GpuBlendOp = .INVALID,
    color_write_mask: GpuColorComponentFlags = .EMPTY,
    enable_blend: bool = false,
    enable_color_write_mask: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuColorTargetBlendState, C.SDL_GPUColorTargetBlendState).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuColorTargetBlendState, C.SDL_GPUColorTargetBlendState).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuColorTargetBlendState, C.SDL_GPUColorTargetBlendState).to_c;
    pub const from_c = c_non_opaque_conversions(GpuColorTargetBlendState, C.SDL_GPUColorTargetBlendState).from_c;

    pub fn none_invalid_if_option_enabled(self: GpuColorTargetBlendState) bool {
        if (self.enable_blend) {
            if (self.alpha_blend_op == .INVALID or self.color_blend_op == .INVALID or self.dst_alpha_blendfactor == .INVALID or self.dst_color_blendfactor == .INVALID or self.src_alpha_blendfactor == .INVALID or self.src_color_blendfactor == .INVALID) return false;
        }
        if (self.enable_color_write_mask and self.color_write_mask.raw == 0) return false;
        return true;
    }
};

pub const GpuIndirectDispatchCommand = extern struct {
    groupcount_x: u32 = 0,
    groupcount_y: u32 = 0,
    groupcount_z: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuIndirectDispatchCommand, C.SDL_GPUIndirectDispatchCommand).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuIndirectDispatchCommand, C.SDL_GPUIndirectDispatchCommand).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuIndirectDispatchCommand, C.SDL_GPUIndirectDispatchCommand).to_c;
    pub const from_c = c_non_opaque_conversions(GpuIndirectDispatchCommand, C.SDL_GPUIndirectDispatchCommand).from_c;
};

pub const GpuIndexedIndirectDrawCommand = extern struct {
    num_indices: u32 = 0,
    num_instances: u32 = 0,
    first_index: u32 = 0,
    vertex_offset: i32 = 0,
    first_instance: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuIndexedIndirectDrawCommand, C.SDL_GPUIndexedIndirectDrawCommand).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuIndexedIndirectDrawCommand, C.SDL_GPUIndexedIndirectDrawCommand).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuIndexedIndirectDrawCommand, C.SDL_GPUIndexedIndirectDrawCommand).to_c;
    pub const from_c = c_non_opaque_conversions(GpuIndexedIndirectDrawCommand, C.SDL_GPUIndexedIndirectDrawCommand).from_c;
};

pub const GpuIndirectDrawCommand = extern struct {
    num_vertices: u32 = 0,
    num_instances: u32 = 0,
    first_vertex: u32 = 0,
    first_instance: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuIndirectDrawCommand, C.SDL_GPUIndirectDrawCommand).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuIndirectDrawCommand, C.SDL_GPUIndirectDrawCommand).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuIndirectDrawCommand, C.SDL_GPUIndirectDrawCommand).to_c;
    pub const from_c = c_non_opaque_conversions(GpuIndirectDrawCommand, C.SDL_GPUIndirectDrawCommand).from_c;
};

pub const GpuBufferRegion = extern struct {
    buffer: ?*GpuBuffer = null,
    offset: u32 = 0,
    size: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBufferRegion, C.SDL_GPUBufferRegion).from_c;
};

pub const GpuBufferLocation = extern struct {
    buffer: ?*GpuBuffer = null,
    offset: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBufferLocation, C.SDL_GPUBufferLocation).from_c;
};

pub const GpuBlitRegion = extern struct {
    texture: ?*GpuTexture = null,
    mip_level: u32 = 0,
    layer_or_depth_plane: u32 = 0,
    x: u32 = 0,
    y: u32 = 0,
    w: u32 = 0,
    h: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBlitRegion, C.SDL_GPUBlitRegion).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBlitRegion, C.SDL_GPUBlitRegion).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuBlitRegion, C.SDL_GPUBlitRegion).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBlitRegion, C.SDL_GPUBlitRegion).from_c;
};

pub const GpuTextureRegion = extern struct {
    texture: ?*GpuTexture = null,
    mip_level: u32 = 0,
    layer: u32 = 0,
    x: u32 = 0,
    y: u32 = 0,
    z: u32 = 0,
    w: u32 = 0,
    h: u32 = 0,
    d: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTextureRegion, C.SDL_GPUTextureRegion).from_c;
};

pub const GpuTextureLocation = extern struct {
    texture: ?*GpuTexture = null,
    mip_level: u32 = 0,
    layer: u32 = 0,
    x: u32 = 0,
    y: u32 = 0,
    z: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTextureLocation, C.SDL_GPUTextureLocation).from_c;
};

pub const GpuTransferBufferLocation = extern struct {
    transfer_buffer: ?*GpuTransferBuffer = null,
    offset: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTransferBufferLocation, C.SDL_GPUTransferBufferLocation).from_c;
};

pub const GpuTextureTransferInfo = extern struct {
    transfer_buffer: ?*GpuTransferBuffer = null,
    offset: u32 = 0,
    pixels_per_row: u32 = 0,
    rows_per_layer: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTextureTransferInfo, C.SDL_GPUTextureTransferInfo).from_c;
};

pub const GpuSamplerCreateInfo = extern struct {
    min_filter: GpuFilterMode = .LINEAR,
    mag_filter: GpuFilterMode = .LINEAR,
    mipmap_mode: GpuSamplerMipmapMode = .LINEAR,
    address_mode_x: GpuSamplerAddressMode = .CLAMP_TO_EDGE,
    address_mode_y: GpuSamplerAddressMode = .CLAMP_TO_EDGE,
    address_mode_z: GpuSamplerAddressMode = .CLAMP_TO_EDGE,
    mip_lod_bias: f32 = 0,
    max_anisotropy: f32 = 0,
    compare_op: GpuCompareOp = .INVALID,
    min_lod: f32 = 0,
    max_lod: f32 = 0,
    enable_anisotropy: bool = false,
    enable_compare: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    props: PropertiesID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuSamplerCreateInfo, C.SDL_GPUSamplerCreateInfo).from_c;

    pub const CreateProps = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_GPU_SAMPLER_CREATE_NAME_STRING);
    };
};

pub const GpuColorTargetInfo = extern struct {
    texture: ?*GpuTexture = null,
    mip_level: u32 = 0,
    layer_or_depth_plane: u32 = 0,
    clear_color: FColor = FColor.new(.{ .R = 0, .G = 0, .B = 0, .A = 1 }),
    load_op: GpuLoadOp = .LOAD,
    store_op: GpuStoreOp = .STORE,
    resolve_texture: ?*GpuTexture = null,
    resolve_mip_level: u32 = 0,
    resolve_layer: u32 = 0,
    cycle: bool = false,
    cycle_resolve_texture: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuColorTargetInfo, C.SDL_GPUColorTargetInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuColorTargetInfo, C.SDL_GPUColorTargetInfo).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuColorTargetInfo, C.SDL_GPUColorTargetInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuColorTargetInfo, C.SDL_GPUColorTargetInfo).from_c;
};

pub const GpuDepthStencilTargetInfo = extern struct {
    texture: ?*GpuTexture = null,
    clear_depth: f32 = 0,
    load_op: GpuLoadOp = .LOAD,
    store_op: GpuStoreOp = .STORE,
    stencil_load_op: GpuLoadOp = .LOAD,
    stencil_store_op: GpuStoreOp = .STORE,
    cycle: bool = false,
    clear_stencil: u8 = 0,
    _padding1: u8 = 0,
    _padding2: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuDepthStencilTargetInfo, C.SDL_GPUDepthStencilTargetInfo).from_c;
};

pub const GpuViewport = extern struct {
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,
    min_depth: f32 = 0,
    max_depth: f32 = 0,

    pub fn from_rect(rect: RectF, min_depth: f32, max_depth: f32) GpuViewport {
        // VERIFY: Rect2 exposes pos/size, not x/y/w/h fields.
        return GpuViewport{
            .x = rect.pos.x,
            .y = rect.pos.y,
            .w = rect.size.x,
            .h = rect.size.y,
            .min_depth = min_depth,
            .max_depth = max_depth,
        };
    }

    pub const to_c_ptr = c_non_opaque_conversions(GpuViewport, C.SDL_GPUViewport).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuViewport, C.SDL_GPUViewport).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuViewport, C.SDL_GPUViewport).to_c;
    pub const from_c = c_non_opaque_conversions(GpuViewport, C.SDL_GPUViewport).from_c;
};

pub const GpuBufferBinding = extern struct {
    buffer: ?*GpuBuffer = null,
    offset: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBufferBinding, C.SDL_GPUBufferBinding).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBufferBinding, C.SDL_GPUBufferBinding).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuBufferBinding, C.SDL_GPUBufferBinding).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBufferBinding, C.SDL_GPUBufferBinding).from_c;
};

pub const GpuTextureSamplerBinding = extern struct {
    texture: ?*GpuTexture = null,
    sampler: ?*GpuTextureSampler = null,

    pub const to_c_ptr = c_non_opaque_conversions(GpuTextureSamplerBinding, C.SDL_GPUTextureSamplerBinding).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuTextureSamplerBinding, C.SDL_GPUTextureSamplerBinding).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuTextureSamplerBinding, C.SDL_GPUTextureSamplerBinding).to_c;
    pub const from_c = c_non_opaque_conversions(GpuTextureSamplerBinding, C.SDL_GPUTextureSamplerBinding).from_c;
};

pub const GpuStorageBufferReadWriteBinding = extern struct {
    buffer: ?*GpuBuffer = null,
    cycle: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuStorageBufferReadWriteBinding, C.SDL_GPUStorageBufferReadWriteBinding).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuStorageBufferReadWriteBinding, C.SDL_GPUStorageBufferReadWriteBinding).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuStorageBufferReadWriteBinding, C.SDL_GPUStorageBufferReadWriteBinding).to_c;
    pub const from_c = c_non_opaque_conversions(GpuStorageBufferReadWriteBinding, C.SDL_GPUStorageBufferReadWriteBinding).from_c;
};

pub const GpuStorageTextureReadWriteBinding = extern struct {
    texture: ?*GpuTexture = null,
    mip_level: u32 = 0,
    layer: u32 = 0,
    cycle: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuStorageTextureReadWriteBinding, C.SDL_GPUStorageTextureReadWriteBinding).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuStorageTextureReadWriteBinding, C.SDL_GPUStorageTextureReadWriteBinding).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuStorageTextureReadWriteBinding, C.SDL_GPUStorageTextureReadWriteBinding).to_c;
    pub const from_c = c_non_opaque_conversions(GpuStorageTextureReadWriteBinding, C.SDL_GPUStorageTextureReadWriteBinding).from_c;
};

pub const GpuBlitInfo = extern struct {
    source: GpuBlitRegion = .{},
    destination: GpuBlitRegion = .{},
    load_op: GpuLoadOp = .LOAD,
    clear_color: FColor = FColor.new(.{ .R = 0, .G = 0, .B = 0, .A = 1 }),
    flip_mode: FlipMode = .NONE,
    filter: GpuFilterMode = .LINEAR,
    cycle: bool = false,
    _padding1: u8 = 0,
    _padding2: u8 = 0,
    _padding3: u8 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).from_c_ptr_const;
    pub const to_c = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuBlitInfo, C.SDL_GPUBlitInfo).from_c;
};

pub const GpuSwapchainComposition = enum(c_uint) {
    SDR = C.SDL_GPU_SWAPCHAINCOMPOSITION_SDR,
    SDR_LINEAR = C.SDL_GPU_SWAPCHAINCOMPOSITION_SDR_LINEAR,
    HDR_EXTENDED_LINEAR = C.SDL_GPU_SWAPCHAINCOMPOSITION_HDR_EXTENDED_LINEAR,
    HDR10_ST2084 = C.SDL_GPU_SWAPCHAINCOMPOSITION_HDR10_ST2084,

    pub const to_c = c_enum_conversions(GpuSwapchainComposition, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuSwapchainComposition, c_uint).from_c;
};

pub const GpuTransferBufferUsage = enum(c_uint) {
    UPLOAD = C.SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD,
    DOWNLOAD = C.SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD,

    pub const to_c = c_enum_conversions(GpuTransferBufferUsage, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuTransferBufferUsage, c_uint).from_c;
};

pub const GpuShaderStage = enum(c_uint) {
    VERTEX = C.SDL_GPU_SHADERSTAGE_VERTEX,
    FRAGMENT = C.SDL_GPU_SHADERSTAGE_FRAGMENT,

    pub const to_c = c_enum_conversions(GpuShaderStage, C.SDL_GPUShaderStage).to_c;
    pub const from_c = c_enum_conversions(GpuShaderStage, C.SDL_GPUShaderStage).from_c;
};

pub const GpuVertexInputRate = enum(c_uint) {
    VERTEX = C.SDL_GPU_VERTEXINPUTRATE_VERTEX,
    INSTANCE = C.SDL_GPU_VERTEXINPUTRATE_INSTANCE,

    pub const to_c = c_enum_conversions(GpuVertexInputRate, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuVertexInputRate, c_uint).from_c;
};

pub const GpuFilterMode = enum(c_uint) {
    NEAREST = C.SDL_GPU_FILTER_NEAREST,
    LINEAR = C.SDL_GPU_FILTER_LINEAR,

    pub const to_c = c_enum_conversions(GpuFilterMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuFilterMode, c_uint).from_c;
};

pub const GpuSamplerMipmapMode = enum(c_uint) {
    NEAREST = C.SDL_GPU_SAMPLERMIPMAPMODE_NEAREST,
    LINEAR = C.SDL_GPU_SAMPLERMIPMAPMODE_LINEAR,

    pub const to_c = c_enum_conversions(GpuSamplerMipmapMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuSamplerMipmapMode, c_uint).from_c;
};

pub const GpuSamplerAddressMode = enum(c_uint) {
    REPEAT = C.SDL_GPU_SAMPLERADDRESSMODE_REPEAT,
    MIRRORED_REPEAT = C.SDL_GPU_SAMPLERADDRESSMODE_MIRRORED_REPEAT,
    CLAMP_TO_EDGE = C.SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,

    pub const to_c = c_enum_conversions(GpuSamplerAddressMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuSamplerAddressMode, c_uint).from_c;
};

pub const GpuPresentMode = enum(c_uint) {
    VSYNC = C.SDL_GPU_PRESENTMODE_VSYNC,
    IMMEDIATE = C.SDL_GPU_PRESENTMODE_IMMEDIATE,
    MAILBOX = C.SDL_GPU_PRESENTMODE_MAILBOX,

    pub const to_c = c_enum_conversions(GpuPresentMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuPresentMode, c_uint).from_c;
};

pub const GpuBlendFactor = enum(c_uint) {
    INVALID = C.SDL_GPU_BLENDFACTOR_INVALID,
    ZERO = C.SDL_GPU_BLENDFACTOR_ZERO,
    ONE = C.SDL_GPU_BLENDFACTOR_ONE,
    SRC_COLOR = C.SDL_GPU_BLENDFACTOR_SRC_COLOR,
    ONE_MINUS_SRC_COLOR = C.SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_COLOR,
    DST_COLOR = C.SDL_GPU_BLENDFACTOR_DST_COLOR,
    ONE_MINUS_DST_COLOR = C.SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_COLOR,
    SRC_ALPHA = C.SDL_GPU_BLENDFACTOR_SRC_ALPHA,
    ONE_MINUS_SRC_ALPHA = C.SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
    DST_ALPHA = C.SDL_GPU_BLENDFACTOR_DST_ALPHA,
    ONE_MINUS_DST_ALPHA = C.SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_ALPHA,
    CONSTANT_COLOR = C.SDL_GPU_BLENDFACTOR_CONSTANT_COLOR,
    ONE_MINUS_CONSTANT_COLOR = C.SDL_GPU_BLENDFACTOR_ONE_MINUS_CONSTANT_COLOR,
    SRC_ALPHA_SATURATE = C.SDL_GPU_BLENDFACTOR_SRC_ALPHA_SATURATE,

    pub const to_c = c_enum_conversions(GpuBlendFactor, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuBlendFactor, c_uint).from_c;
};

pub const GpuBlendOp = enum(c_uint) {
    INVALID = C.SDL_GPU_BLENDOP_INVALID,
    ADD = C.SDL_GPU_BLENDOP_ADD,
    SUBTRACT = C.SDL_GPU_BLENDOP_SUBTRACT,
    REVERSE_SUBTRACT = C.SDL_GPU_BLENDOP_REVERSE_SUBTRACT,
    MIN = C.SDL_GPU_BLENDOP_MIN,
    MAX = C.SDL_GPU_BLENDOP_MAX,

    pub const to_c = c_enum_conversions(GpuBlendOp, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuBlendOp, c_uint).from_c;
};

pub const GpuCompareOp = enum(c_uint) {
    INVALID = C.SDL_GPU_COMPAREOP_INVALID,
    NEVER = C.SDL_GPU_COMPAREOP_NEVER,
    LESS = C.SDL_GPU_COMPAREOP_LESS,
    EQUAL = C.SDL_GPU_COMPAREOP_EQUAL,
    LESS_OR_EQUAL = C.SDL_GPU_COMPAREOP_LESS_OR_EQUAL,
    GREATER = C.SDL_GPU_COMPAREOP_GREATER,
    NOT_EQUAL = C.SDL_GPU_COMPAREOP_NOT_EQUAL,
    GREATER_OR_EQUAL = C.SDL_GPU_COMPAREOP_GREATER_OR_EQUAL,
    ALWAYS = C.SDL_GPU_COMPAREOP_ALWAYS,

    pub const to_c = c_enum_conversions(GpuCompareOp, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuCompareOp, c_uint).from_c;
};

pub const GpuStencilOp = enum(c_uint) {
    INVALID = C.SDL_GPU_STENCILOP_INVALID,
    KEEP = C.SDL_GPU_STENCILOP_KEEP,
    ZERO = C.SDL_GPU_STENCILOP_ZERO,
    REPLACE = C.SDL_GPU_STENCILOP_REPLACE,
    INCREMENT_AND_CLAMP = C.SDL_GPU_STENCILOP_INCREMENT_AND_CLAMP,
    DECREMENT_AND_CLAMP = C.SDL_GPU_STENCILOP_DECREMENT_AND_CLAMP,
    INVERT = C.SDL_GPU_STENCILOP_INVERT,
    INCREMENT_AND_WRAP = C.SDL_GPU_STENCILOP_INCREMENT_AND_WRAP,
    DECREMENT_AND_WRAP = C.SDL_GPU_STENCILOP_DECREMENT_AND_WRAP,

    pub const to_c = c_enum_conversions(GpuStencilOp, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuStencilOp, c_uint).from_c;
};

pub const GpuFillMode = enum(c_uint) {
    FILL = C.SDL_GPU_FILLMODE_FILL,
    LINE = C.SDL_GPU_FILLMODE_LINE,

    pub const to_c = c_enum_conversions(GpuFillMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuFillMode, c_uint).from_c;
};

pub const GpuCullMode = enum(c_uint) {
    NONE = C.SDL_GPU_CULLMODE_NONE,
    FRONT = C.SDL_GPU_CULLMODE_FRONT,
    BACK = C.SDL_GPU_CULLMODE_BACK,

    pub const to_c = c_enum_conversions(GpuCullMode, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuCullMode, c_uint).from_c;
};

pub const GpuFrontFaceWinding = enum(c_uint) {
    CCW = C.SDL_GPU_FRONTFACE_COUNTER_CLOCKWISE,
    CW = C.SDL_GPU_FRONTFACE_CLOCKWISE,

    pub const to_c = c_enum_conversions(GpuFrontFaceWinding, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuFrontFaceWinding, c_uint).from_c;
};

pub const GpuVertexElementFormat = enum(c_uint) {
    INVALID = C.SDL_GPU_VERTEXELEMENTFORMAT_INVALID,
    I32_x1 = C.SDL_GPU_VERTEXELEMENTFORMAT_INT,
    I32_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_INT2,
    I32_x3 = C.SDL_GPU_VERTEXELEMENTFORMAT_INT3,
    I32_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_INT4,
    U32_x1 = C.SDL_GPU_VERTEXELEMENTFORMAT_UINT,
    U32_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_UINT2,
    U32_x3 = C.SDL_GPU_VERTEXELEMENTFORMAT_UINT3,
    U32_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_UINT4,
    F32_x1 = C.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT,
    F32_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2,
    F32_x3 = C.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT3,
    F32_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4,
    I8_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_BYTE2,
    I8_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_BYTE4,
    U8_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_UBYTE2,
    U8_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4,
    I8_x2_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_BYTE2_NORM,
    I8_x4_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_BYTE4_NORM,
    U8_x2_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_UBYTE2_NORM,
    U8_x4_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM,
    I16_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_SHORT2,
    I16_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_SHORT4,
    U16_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_USHORT2,
    U16_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_USHORT4,
    I16_x2_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_SHORT2_NORM,
    I16_x4_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_SHORT4_NORM,
    U16_x2_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_USHORT2_NORM,
    U16_x4_normalized = C.SDL_GPU_VERTEXELEMENTFORMAT_USHORT4_NORM,
    F16_x2 = C.SDL_GPU_VERTEXELEMENTFORMAT_HALF2,
    F16_x4 = C.SDL_GPU_VERTEXELEMENTFORMAT_HALF4,

    pub const to_c = c_enum_conversions(GpuVertexElementFormat, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuVertexElementFormat, c_uint).from_c;

    pub fn size(self: GpuVertexElementFormat) usize {
        return switch (self) {
            .INVALID => 0,
            // VERIFY: the two-byte formats were missing from this exhaustive
            // switch.
            .I8_x2,
            .U8_x2,
            .I8_x2_normalized,
            .U8_x2_normalized,
            => 2,
            .I32_x1,
            .U32_x1,
            .F32_x1,
            .I16_x2,
            .U16_x2,
            .I16_x2_normalized,
            .U16_x2_normalized,
            .F16_x2,
            .I8_x4,
            .U8_x4,
            .I8_x4_normalized,
            .U8_x4_normalized,
            => 4,
            .I32_x2,
            .U32_x2,
            .F32_x2,
            .I16_x4,
            .U16_x4,
            .I16_x4_normalized,
            .U16_x4_normalized,
            .F16_x4,
            => 8,
            .I32_x3, .U32_x3, .F32_x3 => 12,
            .I32_x4, .U32_x4, .F32_x4 => 16,
        };
    }

    const CH_KIND = enum(u8) {
        F,
        U,
        I,
        X,
    };

    /// This does not guarantee the best fit type will necessarily be valid, it
    /// just returns the `GpuVertexElementFormat` that has the closest size and
    /// type semantics. It cannot infer any `XXX_xN_normalized` types.
    pub fn best_fit_from_zig_type(comptime zig_type: type) GpuVertexElementFormat {
        const INFO = @typeInfo(zig_type);
        if (INFO == .int or INFO == .@"enum") {
            const INT = if (INFO == .int) INFO.int else @typeInfo(INFO.@"enum".tag_type).int;
            switch (INT.signedness) {
                .unsigned => switch (INT.bits) {
                    1...8 => return GpuVertexElementFormat.U8_x4, // FIRST ELEMENT ONLY
                    9...16 => return GpuVertexElementFormat.U16_x2, // FIRST ELEMENT ONLY
                    17...32 => return GpuVertexElementFormat.U32_x1,
                    33...64 => return GpuVertexElementFormat.U32_x2, // PACKED
                    65...128 => return GpuVertexElementFormat.U32_x4, // PACKED
                    else => return GpuVertexElementFormat.INVALID,
                },
                .signed => switch (INT.bits) {
                    1...8 => return GpuVertexElementFormat.I8_x4, // FIRST ELEMENT ONLY
                    9...16 => return GpuVertexElementFormat.I16_x2, // FIRST ELEMENT ONLY
                    17...32 => return GpuVertexElementFormat.I32_x1,
                    33...64 => return GpuVertexElementFormat.U32_x2, // PACKED
                    65...128 => return GpuVertexElementFormat.U32_x4, // PACKED
                    else => return GpuVertexElementFormat.INVALID,
                },
            }
        }
        if (INFO == .float) {
            const FLOAT = INFO.float;
            switch (FLOAT.bits) {
                1...16 => return GpuVertexElementFormat.F16_x2, // FIRST ELEMENT ONLY
                17...32 => return GpuVertexElementFormat.F32_x1,
                33...64 => return GpuVertexElementFormat.U32_x2, // PACKED
                65...128 => return GpuVertexElementFormat.U32_x4, // PACKED
                else => return GpuVertexElementFormat.INVALID,
            }
        }
        if (INFO == .array or INFO == .vector) {
            const LEN = if (INFO == .array) INFO.array.len else INFO.vector.len;
            if (LEN <= 0 or LEN > 16) return GpuVertexElementFormat.INVALID;
            const CHILD = if (INFO == .array) INFO.array.child else INFO.vector.child;
            const CHILD_INFO = @typeInfo(CHILD);
            const CHILD_LEN = switch (CHILD_INFO) {
                .int => |CHILD_INT| switch (CHILD_INT.bits) {
                    1...8 => 1,
                    9...16 => 2,
                    17...32 => 4,
                    33...64 => 8,
                    65...128 => 16,
                    else => return GpuVertexElementFormat.INVALID,
                },
                .float => |CHILD_FLOAT| switch (CHILD_FLOAT.bits) {
                    1...8 => 1,
                    9...16 => 2,
                    17...32 => 4,
                    33...64 => 8,
                    65...128 => 16,
                    else => return GpuVertexElementFormat.INVALID,
                },
                else => switch (@sizeOf(CHILD)) {
                    1...16 => @sizeOf(CHILD),
                    else => return GpuVertexElementFormat.INVALID,
                },
            };
            const CHILD_KIND: CH_KIND = recheck: switch (CHILD_INFO) {
                .int => |CHILD_INT| switch (CHILD_INT.signedness) {
                    .unsigned => CH_KIND.U,
                    .signed => CH_KIND.I,
                },
                .@"enum" => |CHILD_ENUM| {
                    continue :recheck @typeInfo(CHILD_ENUM.tag_type);
                },
                .float => CH_KIND.F,
                else => CH_KIND.X,
            };
            const TOTAL_LEN = LEN * CHILD_LEN;
            if (TOTAL_LEN <= 0 or TOTAL_LEN > 16) return GpuVertexElementFormat.INVALID;
            switch (CHILD_KIND) {
                .U, .X => switch (TOTAL_LEN) {
                    1 => GpuVertexElementFormat.U8_x4,
                    2 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U8_x4,
                        2 => GpuVertexElementFormat.U16_x2,
                        else => unreachable,
                    },
                    3 => GpuVertexElementFormat.U32_x1,
                    4 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U8_x4,
                        2 => GpuVertexElementFormat.U16_x2,
                        4 => GpuVertexElementFormat.U32_x1,
                        else => unreachable,
                    },
                    5...7 => GpuVertexElementFormat.U32_x2,
                    8 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U32_x2,
                        2 => GpuVertexElementFormat.U16_x4,
                        4, 8 => GpuVertexElementFormat.U32_x2,
                        else => unreachable,
                    },
                    9...12 => GpuVertexElementFormat.U32_x3,
                    13...16 => GpuVertexElementFormat.U32_x4,
                    else => unreachable,
                },
                .I => switch (TOTAL_LEN) {
                    1 => GpuVertexElementFormat.I8_x4,
                    2 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.I8_x4,
                        2 => GpuVertexElementFormat.I16_x2,
                        else => unreachable,
                    },
                    3 => GpuVertexElementFormat.U32_x1,
                    4 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.I8_x4,
                        2 => GpuVertexElementFormat.I16_x2,
                        4 => GpuVertexElementFormat.I32_x1,
                        else => unreachable,
                    },
                    5...7 => GpuVertexElementFormat.U32_x2,
                    8 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U32_x2,
                        2 => GpuVertexElementFormat.I16_x4,
                        4 => GpuVertexElementFormat.I32_x2,
                        8 => GpuVertexElementFormat.U32_x2,
                        else => unreachable,
                    },
                    9...11 => GpuVertexElementFormat.U32_x3,
                    12 => GpuVertexElementFormat.I32_x3,
                    13...15 => GpuVertexElementFormat.U32_x4,
                    16 => GpuVertexElementFormat.I32_x4,
                    else => unreachable,
                },
                .F => switch (TOTAL_LEN) {
                    1 => GpuVertexElementFormat.U32_x1,
                    2 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U32_x1,
                        2 => GpuVertexElementFormat.F16_x2,
                        else => unreachable,
                    },
                    3 => GpuVertexElementFormat.U32_x1,
                    4 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U32_x1,
                        2 => GpuVertexElementFormat.F16_x2,
                        4 => GpuVertexElementFormat.F32_x1,
                        else => unreachable,
                    },
                    5...7 => GpuVertexElementFormat.U32_x2,
                    8 => switch (CHILD_LEN) {
                        1 => GpuVertexElementFormat.U32_x2,
                        2 => GpuVertexElementFormat.F16_x4,
                        4 => GpuVertexElementFormat.F32_x2,
                        8 => GpuVertexElementFormat.U32_x2,
                        else => unreachable,
                    },
                    9...11 => GpuVertexElementFormat.U32_x3,
                    12 => GpuVertexElementFormat.F32_x3,
                    13...15 => GpuVertexElementFormat.U32_x4,
                    16 => GpuVertexElementFormat.F32_x4,
                    else => unreachable,
                },
            }
        }
        if (Types.type_is_struct(zig_type)) {
            if (Types.type_is_struct_with_all_fields_same_type_any(zig_type)) {
                const ARRAY_LEN = INFO.@"struct".field_names.len;
                const ARRAY_CHILD = INFO.@"struct".fields[0].type;
                const ARRAY = [ARRAY_LEN]ARRAY_CHILD;
                return best_fit_from_zig_type(ARRAY);
            }
        }
        return switch (@sizeOf(zig_type)) {
            1...4 => GpuVertexElementFormat.U32_x1,
            5...8 => GpuVertexElementFormat.U32_x2,
            9...12 => GpuVertexElementFormat.U32_x3,
            13...16 => GpuVertexElementFormat.U32_x4,
            else => GpuVertexElementFormat.INVALID,
        };
    }

    // pub fn compatible_with_texture_format(self: GpuVertexElementFormat, format: GpuTextureFormat) bool {
    //     switch (self) {
    //         .F32_x4 => return,
    //     }
    // }
};

pub const GpuBuffer = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuBuffer, C.SDL_GPUBuffer).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuBuffer, C.SDL_GPUBuffer).from_c_ptr;
};

pub const GpuTransferBuffer = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuTransferBuffer, C.SDL_GPUTransferBuffer).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuTransferBuffer, C.SDL_GPUTransferBuffer).from_c_ptr;
};

pub const GpuTexture = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuTexture, C.SDL_GPUTexture).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuTexture, C.SDL_GPUTexture).from_c_ptr;
};

pub const GpuTextureSampler = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuTextureSampler, C.SDL_GPUSampler).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuTextureSampler, C.SDL_GPUSampler).from_c_ptr;
};

pub const GpuShader = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuShader, C.SDL_GPUShader).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuShader, C.SDL_GPUShader).from_c_ptr;
};

pub const GpuComputePipeline = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuComputePipeline, C.SDL_GPUComputePipeline).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuComputePipeline, C.SDL_GPUComputePipeline).from_c_ptr;
};

pub const GpuGraphicsPipeline = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuGraphicsPipeline, C.SDL_GPUGraphicsPipeline).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuGraphicsPipeline, C.SDL_GPUGraphicsPipeline).from_c_ptr;
};

pub const GpuCommandBuffer = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuCommandBuffer, C.SDL_GPUCommandBuffer).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuCommandBuffer, C.SDL_GPUCommandBuffer).from_c_ptr;

    pub fn insert_debug_label(self: *GpuCommandBuffer, text: [*:0]const u8) void {
        C.SDL_InsertGPUDebugLabel(self.to_c_ptr(), text);
    }
    pub fn push_debug_group(self: *GpuCommandBuffer, name: [*:0]const u8) void {
        C.SDL_PushGPUDebugGroup(self.to_c_ptr(), name);
    }
    pub fn pop_debug_group(self: *GpuCommandBuffer) void {
        C.SDL_PopGPUDebugGroup(self.to_c_ptr());
    }
    pub fn push_vertex_uniform_data(self: *GpuCommandBuffer, slot_index: u32, data_ptr: *const anyopaque, data_len: u32) void {
        C.SDL_PushGPUVertexUniformData(self.to_c_ptr(), slot_index, data_ptr, @intCast(data_len));
    }
    pub fn push_fragment_uniform_data(self: *GpuCommandBuffer, slot_index: u32, data_ptr: *const anyopaque, data_len: u32) void {
        C.SDL_PushGPUFragmentUniformData(self.to_c_ptr(), slot_index, data_ptr, @intCast(data_len));
    }
    pub fn push_compute_uniform_data(self: *GpuCommandBuffer, slot_index: u32, data_ptr: *const anyopaque, data_len: u32) void {
        C.SDL_PushGPUComputeUniformData(self.to_c_ptr(), slot_index, data_ptr, @intCast(data_len));
    }
    pub fn begin_render_pass(self: *GpuCommandBuffer, color_targets: []const GpuColorTargetInfo, opt_depth_stencil_target: ?GpuDepthStencilTargetInfo) Error!*GpuRenderPass {
        if (opt_depth_stencil_target) |depth_stencil_target| {
            return ptr_cast_or_fail_err(*GpuRenderPass, C.SDL_BeginGPURenderPass(self.to_c_ptr(), @ptrCast(@alignCast(color_targets.ptr)), @intCast(color_targets.len), depth_stencil_target.to_c_ptr_const()));
        } else {
            return ptr_cast_or_fail_err(*GpuRenderPass, C.SDL_BeginGPURenderPass(self.to_c_ptr(), @ptrCast(@alignCast(color_targets.ptr)), @intCast(color_targets.len), null));
        }
    }
    pub fn begin_compute_pass(self: *GpuCommandBuffer, storage_texture_bindings: []const GpuStorageTextureReadWriteBinding, storage_buffer_bindings: []const GpuStorageBufferReadWriteBinding) Error!*GpuComputePass {
        return ptr_cast_or_fail_err(*GpuComputePass, C.SDL_BeginGPUComputePass(self.to_c_ptr(), @ptrCast(@alignCast(storage_texture_bindings.ptr)), @intCast(storage_texture_bindings.len), @ptrCast(@alignCast(storage_buffer_bindings.ptr)), @intCast(storage_buffer_bindings.len)));
    }
    pub fn begin_copy_pass(self: *GpuCommandBuffer) Error!*GpuCopyPass {
        return ptr_cast_or_fail_err(*GpuCopyPass, C.SDL_BeginGPUCopyPass(self.to_c_ptr()));
    }
    pub fn generate_mipmaps_for_texture(self: *GpuCommandBuffer, texture: *GpuTexture) void {
        C.SDL_GenerateMipmapsForGPUTexture(self.to_c_ptr(), texture.to_c_ptr());
    }
    pub fn blit_texture(self: *GpuCommandBuffer, blit_info: *const GpuBlitInfo) void {
        C.SDL_BlitGPUTexture(self.to_c_ptr(), blit_info.to_c_ptr_const());
    }
    pub fn aquire_swapchain_texture(self: *GpuCommandBuffer, window: *Window) Error!GpuSwapchainTexture {
        var tex: GpuSwapchainTexture = undefined;
        // VERIFY: the out-parameter needs the address of tex.texture, not a
        // method call on the uninitialized optional pointer.
        try ok_or_null_err(C.SDL_AcquireGPUSwapchainTexture(self.to_c_ptr(), window.to_c_ptr(), @ptrCast(&tex.texture), &tex.w, &tex.h));
        return tex;
    }
    pub fn wait_and_aquire_swapchain_texture(self: *GpuCommandBuffer, window: *Window) Error!GpuSwapchainTexture {
        var tex: GpuSwapchainTexture = undefined;
        // VERIFY: this called the non-blocking acquire function instead of the
        // wait-and-acquire entry point.
        try ok_or_null_err(C.SDL_WaitAndAcquireGPUSwapchainTexture(self.to_c_ptr(), window.to_c_ptr(), @ptrCast(&tex.texture), &tex.w, &tex.h));
        return tex;
    }
    pub fn submit_commands(self: *GpuCommandBuffer) Error!void {
        return ok_or_fail_err(C.SDL_SubmitGPUCommandBuffer(self.to_c_ptr()));
    }
    pub fn submit_commands_and_aquire_fence(self: *GpuCommandBuffer) Error!*GpuFence {
        return ptr_cast_or_fail_err(*GpuFence, C.SDL_SubmitGPUCommandBufferAndAcquireFence(self.to_c_ptr()));
    }
    pub fn cancel_commands(self: *GpuCommandBuffer) Error!void {
        return ok_or_fail_err(C.SDL_CancelGPUCommandBuffer(self.to_c_ptr()));
    }
};

pub const GpuSwapchainTexture = struct {
    texture: ?*GpuTexture,
    w: u32,
    h: u32,
};

pub const GpuRenderPass = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuRenderPass, C.SDL_GPURenderPass).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuRenderPass, C.SDL_GPURenderPass).from_c_ptr;

    pub fn bind_graphics_pipeline(self: *GpuRenderPass, pipeline: *GpuGraphicsPipeline) void {
        C.SDL_BindGPUGraphicsPipeline(self.to_c_ptr(), pipeline.to_c_ptr());
    }
    pub fn set_viewport(self: *GpuRenderPass, viewport: GpuViewport) void {
        // VERIFY: SDL_SetGPUViewport takes a pointer, not a value.
        C.SDL_SetGPUViewport(self.to_c_ptr(), @ptrCast(@alignCast(&viewport)));
    }
    pub fn clear_viewport(self: *GpuRenderPass) void {
        C.SDL_SetGPUViewport(self.to_c_ptr(), null);
    }
    pub fn set_scissor(self: *GpuRenderPass, scissor_rect: Rect) void {
        C.SDL_SetGPUScissor(self.to_c_ptr(), @ptrCast(@alignCast(&scissor_rect)));
    }
    pub fn clear_scissor(self: *GpuRenderPass) void {
        C.SDL_SetGPUScissor(self.to_c_ptr(), null);
    }
    pub fn set_blend_constants(self: *GpuRenderPass, blend_constants: FColor) void {
        // VERIFY: @bitCast rejects the Color wrapper; use the same explicit
        // reinterpretation as the non-opaque conversion helpers.
        C.SDL_SetGPUBlendConstants(self.to_c_ptr(), @as(*const C.SDL_FColor, @ptrCast(@alignCast(&blend_constants))).*);
    }
    pub fn set_stencil_reference_val(self: *GpuRenderPass, ref_val: u8) void {
        C.SDL_SetGPUStencilReference(self.to_c_ptr(), ref_val);
    }
    pub fn bind_vertex_buffers_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, buffer_bindings: []const GpuBufferBinding) void {
        C.SDL_BindGPUVertexBuffers(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(buffer_bindings.ptr)), @intCast(buffer_bindings.len));
    }
    pub fn bind_index_buffer(self: *GpuRenderPass, buffer_binding: *GpuBufferBinding, index_type_size: GpuIndexTypeSize) void {
        C.SDL_BindGPUIndexBuffer(self.to_c_ptr(), buffer_binding.to_c_ptr(), index_type_size.to_c());
    }
    pub fn bind_vertex_samplers_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, sampler_bindings: []const GpuTextureSamplerBinding) void {
        C.SDL_BindGPUVertexSamplers(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(sampler_bindings.ptr)), @intCast(sampler_bindings.len));
    }
    pub fn bind_vertex_storage_textures_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, storage_textures: []const *GpuTexture) void {
        C.SDL_BindGPUVertexStorageTextures(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(storage_textures.ptr)), @intCast(storage_textures.len));
    }
    pub fn bind_vertex_storage_buffers_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, storage_buffers: []const *GpuBuffer) void {
        C.SDL_BindGPUVertexStorageBuffers(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(storage_buffers.ptr)), @intCast(storage_buffers.len));
    }
    pub fn bind_fragment_samplers_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, sampler_bindings: []const GpuTextureSamplerBinding) void {
        C.SDL_BindGPUFragmentSamplers(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(sampler_bindings.ptr)), @intCast(sampler_bindings.len));
    }
    pub fn bind_fragment_storage_textures_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, storage_textures: []const *GpuTexture) void {
        C.SDL_BindGPUFragmentStorageTextures(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(storage_textures.ptr)), @intCast(storage_textures.len));
    }
    pub fn bind_fragment_storage_buffers_to_consecutive_slots(self: *GpuRenderPass, first_slot: u32, storage_buffers: []const *GpuBuffer) void {
        C.SDL_BindGPUFragmentStorageBuffers(self.to_c_ptr(), first_slot, @ptrCast(@alignCast(storage_buffers.ptr)), @intCast(storage_buffers.len));
    }
    pub fn draw_primitives(self: *GpuRenderPass, first_vertex: u32, num_vertexes: u32, first_instance_id: u32, num_instances: u32) void {
        C.SDL_DrawGPUPrimitives(self.to_c_ptr(), num_vertexes, num_instances, first_vertex, first_instance_id);
    }
    pub fn draw_indexed_primitives(self: *GpuRenderPass, vertex_offset_per_index: i32, first_index: u32, num_indexes: u32, first_instance_id: u32, num_instances: u32) void {
        C.SDL_DrawGPUIndexedPrimitives(self.to_c_ptr(), num_indexes, num_instances, first_index, vertex_offset_per_index, first_instance_id);
    }
    pub fn draw_primitives_indirect(self: *GpuRenderPass, buffer: *GpuBuffer, offset: u32, draw_count: u32) void {
        C.SDL_DrawGPUPrimitivesIndirect(self.to_c_ptr(), buffer.to_c_ptr(), offset, draw_count);
    }
    pub fn draw_indexed_primitives_indirect(self: *GpuRenderPass, buffer: *GpuBuffer, offset: u32, draw_count: u32) void {
        C.SDL_DrawGPUIndexedPrimitivesIndirect(self.to_c_ptr(), buffer.to_c_ptr(), offset, draw_count);
    }
    pub fn end_render_pass(self: *GpuRenderPass) void {
        C.SDL_EndGPURenderPass(self.to_c_ptr());
    }
};

pub const GpuComputePass = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuComputePass, C.SDL_GPUComputePass).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuComputePass, C.SDL_GPUComputePass).from_c_ptr;

    pub fn bind_compute_pipeline(pass: *GpuComputePass, pipeline: *GpuComputePipeline) void {
        C.SDL_BindGPUComputePipeline(pass.to_c_ptr(), pipeline.to_c_ptr());
    }
    pub fn bind_compute_samplers(pass: *GpuComputePass, first_slot: u32, bindings: []const GpuTextureSamplerBinding) void {
        C.SDL_BindGPUComputeSamplers(pass.to_c_ptr(), first_slot, @ptrCast(bindings.ptr), @intCast(bindings.len));
    }
    pub fn bind_compute_storage_textures(pass: *GpuComputePass, first_slot: u32, textures: []const ?*GpuTexture) void {
        C.SDL_BindGPUComputeStorageTextures(pass.to_c_ptr(), first_slot, @ptrCast(textures.ptr), @intCast(textures.len));
    }
    pub fn bind_compute_storage_buffers(pass: *GpuComputePass, first_slot: u32, buffers: []const ?*GpuBuffer) void {
        C.SDL_BindGPUComputeStorageBuffers(pass.to_c_ptr(), first_slot, @ptrCast(buffers.ptr), @intCast(buffers.len));
    }
    pub fn dispatch(pass: *GpuComputePass, x: u32, y: u32, z: u32) void {
        C.SDL_DispatchGPUCompute(pass.to_c_ptr(), x, y, z);
    }
    pub fn dispatch_indirect(pass: *GpuComputePass, buffer: *GpuBuffer, offset: u32) void {
        C.SDL_DispatchGPUComputeIndirect(pass.to_c_ptr(), buffer.to_c_ptr(), offset);
    }
    pub fn end_compute_pass(pass: *GpuComputePass) void {
        C.SDL_EndGPUComputePass(pass.to_c_ptr());
    }
};

pub const GpuCopyPass = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuCopyPass, C.SDL_GPUCopyPass).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuCopyPass, C.SDL_GPUCopyPass).from_c_ptr;

    pub fn upload_from_transfer_buffer_to_gpu_texture(self: *GpuCopyPass, source: GpuTextureTransferInfo, dest: GpuTextureRegion, cycle: bool) void {
        return C.SDL_UploadToGPUTexture(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const(), cycle);
    }
    pub fn upload_from_transfer_buffer_to_gpu_buffer(self: *GpuCopyPass, source: GpuTransferBufferLocation, dest: GpuBufferRegion, cycle: bool) void {
        return C.SDL_UploadToGPUBuffer(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const(), cycle);
    }
    pub fn copy_from_gpu_texture_to_gpu_texture(self: *GpuCopyPass, source: GpuTextureLocation, dest: GpuTextureLocation, size: Vec3u, cycle: bool) void {
        return C.SDL_CopyGPUTextureToTexture(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const(), size.x, size.y, size.z, cycle);
    }
    pub fn copy_from_gpu_buffer_to_gpu_buffer(self: *GpuCopyPass, source: GpuBufferLocation, dest: GpuBufferLocation, copy_len: u32, cycle: bool) void {
        return C.SDL_CopyGPUBufferToBuffer(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const(), copy_len, cycle);
    }
    pub fn download_from_gpu_texture_to_transfer_buffer(self: *GpuCopyPass, source: GpuTextureRegion, dest: GpuTextureTransferInfo) void {
        return C.SDL_DownloadFromGPUTexture(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const());
    }
    pub fn download_from_gpu_buffer_to_transfer_buffer(self: *GpuCopyPass, source: GpuBufferRegion, dest: GpuTransferBufferLocation) void {
        return C.SDL_DownloadFromGPUBuffer(self.to_c_ptr(), source.to_c_ptr_const(), dest.to_c_ptr_const());
    }
    pub fn end_copy_pass(self: *GpuCopyPass) void {
        return C.SDL_EndGPUCopyPass(self.to_c_ptr());
    }
};

pub const GpuFence = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuFence, C.SDL_GPUFence).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(GpuFence, C.SDL_GPUFence).from_c_ptr;
};

pub const GpuPrimitiveType = enum(c_uint) {
    TRIANGLE_LIST = C.SDL_GPU_PRIMITIVETYPE_TRIANGLELIST,
    TRIANGLE_STRIP = C.SDL_GPU_PRIMITIVETYPE_TRIANGLESTRIP,
    LINE_LIST = C.SDL_GPU_PRIMITIVETYPE_LINELIST,
    LINE_STRIP = C.SDL_GPU_PRIMITIVETYPE_LINESTRIP,
    POINT_LIST = C.SDL_GPU_PRIMITIVETYPE_POINTLIST,

    pub const to_c = c_enum_conversions(GpuPrimitiveType, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuPrimitiveType, c_uint).from_c;
};

pub const GpuLoadOp = enum(c_uint) {
    LOAD = C.SDL_GPU_LOADOP_LOAD,
    CLEAR = C.SDL_GPU_LOADOP_CLEAR,
    DONT_CARE = C.SDL_GPU_LOADOP_DONT_CARE,

    pub const to_c = c_enum_conversions(GpuLoadOp, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuLoadOp, c_uint).from_c;
};

pub const GpuStoreOp = enum(c_uint) {
    STORE = C.SDL_GPU_STOREOP_STORE,
    DONT_CARE = C.SDL_GPU_STOREOP_DONT_CARE,
    RESOLVE = C.SDL_GPU_STOREOP_RESOLVE,
    RESOLVE_AND_STORE = C.SDL_GPU_STOREOP_RESOLVE_AND_STORE,

    pub const to_c = c_enum_conversions(GpuStoreOp, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuStoreOp, c_uint).from_c;
};

pub const GpuIndexTypeSize = enum(c_uint) {
    U16 = C.SDL_GPU_INDEXELEMENTSIZE_16BIT,
    U32 = C.SDL_GPU_INDEXELEMENTSIZE_32BIT,

    pub const to_c = c_enum_conversions(GpuIndexTypeSize, C.SDL_GPUIndexElementSize).to_c;
    pub const from_c = c_enum_conversions(GpuIndexTypeSize, C.SDL_GPUIndexElementSize).from_c;

    pub fn size(self: GpuIndexTypeSize) u32 {
        switch (self) {
            .U16 => return 2,
            .U32 => return 4,
        }
    }
};

pub const GpuTextureFormat = enum(C.SDL_GPUTextureFormat) {
    INVALID = C.SDL_GPU_TEXTUREFORMAT_INVALID,
    // UNSIGNED NORMALIZED FLOAT TYPES
    A8_UNORM = C.SDL_GPU_TEXTUREFORMAT_A8_UNORM,
    R8_UNORM = C.SDL_GPU_TEXTUREFORMAT_R8_UNORM,
    R8G8_UNORM = C.SDL_GPU_TEXTUREFORMAT_R8G8_UNORM,
    R8G8B8A8_UNORM = C.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
    R16_UNORM = C.SDL_GPU_TEXTUREFORMAT_R16_UNORM,
    R16G16_UNORM = C.SDL_GPU_TEXTUREFORMAT_R16G16_UNORM,
    R16G16B16A16_UNORM = C.SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UNORM,
    R10G10B10A2_UNORM = C.SDL_GPU_TEXTUREFORMAT_R10G10B10A2_UNORM,
    B5G6R5_UNORM = C.SDL_GPU_TEXTUREFORMAT_B5G6R5_UNORM,
    B5G5R5A1_UNORM = C.SDL_GPU_TEXTUREFORMAT_B5G5R5A1_UNORM,
    B4G4R4A4_UNORM = C.SDL_GPU_TEXTUREFORMAT_B4G4R4A4_UNORM,
    B8G8R8A8_UNORM = C.SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM,
    // COMPRESSED UNSIGNED NORMALIZED FLOAT TYPES
    BC1_RGBA_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC1_RGBA_UNORM,
    BC2_RGBA_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC2_RGBA_UNORM,
    BC3_RGBA_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC3_RGBA_UNORM,
    BC4_R_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC4_R_UNORM,
    BC5_RG_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC5_RG_UNORM,
    BC7_RGBA_UNORM = C.SDL_GPU_TEXTUREFORMAT_BC7_RGBA_UNORM,
    BC6H_RGB_FLOAT = C.SDL_GPU_TEXTUREFORMAT_BC6H_RGB_FLOAT,
    BC6H_RGB_UFLOAT = C.SDL_GPU_TEXTUREFORMAT_BC6H_RGB_UFLOAT,
    // SIGNED NORMALIZED FLOAT TYPES
    R8_SNORM = C.SDL_GPU_TEXTUREFORMAT_R8_SNORM,
    R8G8_SNORM = C.SDL_GPU_TEXTUREFORMAT_R8G8_SNORM,
    R8G8B8A8_SNORM = C.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_SNORM,
    R16_SNORM = C.SDL_GPU_TEXTUREFORMAT_R16_SNORM,
    R16G16_SNORM = C.SDL_GPU_TEXTUREFORMAT_R16G16_SNORM,
    R16G16B16A16_SNORM = C.SDL_GPU_TEXTUREFORMAT_R16G16B16A16_SNORM,
    // HIGH-PRECISION TYPES
    R16_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R16_FLOAT,
    R16G16_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R16G16_FLOAT,
    R16G16B16A16_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R16G16B16A16_FLOAT,
    R32_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R32_FLOAT,
    R32G32_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R32G32_FLOAT,
    R32G32B32A32_FLOAT = C.SDL_GPU_TEXTUREFORMAT_R32G32B32A32_FLOAT,
    R11G11B10_UFLOAT = C.SDL_GPU_TEXTUREFORMAT_R11G11B10_UFLOAT,
    // UINT TYPES
    R8_UINT = C.SDL_GPU_TEXTUREFORMAT_R8_UINT,
    R8G8_UINT = C.SDL_GPU_TEXTUREFORMAT_R8G8_UINT,
    R8G8B8A8_UINT = C.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UINT,
    R16_UINT = C.SDL_GPU_TEXTUREFORMAT_R16_UINT,
    R16G16_UINT = C.SDL_GPU_TEXTUREFORMAT_R16G16_UINT,
    R16G16B16A16_UINT = C.SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UINT,
    R32_UINT = C.SDL_GPU_TEXTUREFORMAT_R32_UINT,
    R32G32_UINT = C.SDL_GPU_TEXTUREFORMAT_R32G32_UINT,
    R32G32B32A32_UINT = C.SDL_GPU_TEXTUREFORMAT_R32G32B32A32_UINT,
    // INT TYPES
    R8_INT = C.SDL_GPU_TEXTUREFORMAT_R8_INT,
    R8G8_INT = C.SDL_GPU_TEXTUREFORMAT_R8G8_INT,
    R8G8B8A8_INT = C.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_INT,
    R16_INT = C.SDL_GPU_TEXTUREFORMAT_R16_INT,
    R16G16_INT = C.SDL_GPU_TEXTUREFORMAT_R16G16_INT,
    R16G16B16A16_INT = C.SDL_GPU_TEXTUREFORMAT_R16G16B16A16_INT,
    R32_INT = C.SDL_GPU_TEXTUREFORMAT_R32_INT,
    R32G32_INT = C.SDL_GPU_TEXTUREFORMAT_R32G32_INT,
    R32G32B32A32_INT = C.SDL_GPU_TEXTUREFORMAT_R32G32B32A32_INT,
    //SRGB UNSIGNED NORMALIZED FLOAT TYPES
    R8G8B8A8_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM_SRGB,
    B8G8R8A8_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM_SRGB,
    // SRGB COMPRESSED UNSIGNED NORMALIZED FLOAT TYPES
    BC1_RGBA_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_BC1_RGBA_UNORM_SRGB,
    BC2_RGBA_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_BC2_RGBA_UNORM_SRGB,
    BC3_RGBA_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_BC3_RGBA_UNORM_SRGB,
    BC7_RGBA_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_BC7_RGBA_UNORM_SRGB,
    // DEPTH MODES
    D16_UNORM = C.SDL_GPU_TEXTUREFORMAT_D16_UNORM,
    D24_UNORM = C.SDL_GPU_TEXTUREFORMAT_D24_UNORM,
    D32_FLOAT = C.SDL_GPU_TEXTUREFORMAT_D32_FLOAT,
    D24_UNORM_S8_UINT = C.SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT,
    D32_FLOAT_S8_UINT = C.SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT,
    // SPECIAL COMPRESSED MODES
    ASTC_4x4_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_4x4_UNORM,
    ASTC_5x4_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x4_UNORM,
    ASTC_5x5_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x5_UNORM,
    ASTC_6x5_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x5_UNORM,
    ASTC_6x6_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x6_UNORM,
    ASTC_8x5_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x5_UNORM,
    ASTC_8x6_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x6_UNORM,
    ASTC_8x8_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x8_UNORM,
    ASTC_10x5_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x5_UNORM,
    ASTC_10x6_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x6_UNORM,
    ASTC_10x8_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x8_UNORM,
    ASTC_10x10_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x10_UNORM,
    ASTC_12x10_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x10_UNORM,
    ASTC_12x12_UNORM = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x12_UNORM,
    ASTC_4x4_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_4x4_UNORM_SRGB,
    ASTC_5x4_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x4_UNORM_SRGB,
    ASTC_5x5_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x5_UNORM_SRGB,
    ASTC_6x5_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x5_UNORM_SRGB,
    ASTC_6x6_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x6_UNORM_SRGB,
    ASTC_8x5_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x5_UNORM_SRGB,
    ASTC_8x6_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x6_UNORM_SRGB,
    ASTC_8x8_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x8_UNORM_SRGB,
    ASTC_10x5_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x5_UNORM_SRGB,
    ASTC_10x6_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x6_UNORM_SRGB,
    ASTC_10x8_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x8_UNORM_SRGB,
    ASTC_10x10_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x10_UNORM_SRGB,
    ASTC_12x10_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x10_UNORM_SRGB,
    ASTC_12x12_UNORM_SRGB = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x12_UNORM_SRGB,
    ASTC_4x4_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_4x4_FLOAT,
    ASTC_5x4_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x4_FLOAT,
    ASTC_5x5_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_5x5_FLOAT,
    ASTC_6x5_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x5_FLOAT,
    ASTC_6x6_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_6x6_FLOAT,
    ASTC_8x5_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x5_FLOAT,
    ASTC_8x6_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x6_FLOAT,
    ASTC_8x8_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_8x8_FLOAT,
    ASTC_10x5_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x5_FLOAT,
    ASTC_10x6_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x6_FLOAT,
    ASTC_10x8_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x8_FLOAT,
    ASTC_10x10_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_10x10_FLOAT,
    ASTC_12x10_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x10_FLOAT,
    ASTC_12x12_FLOAT = C.SDL_GPU_TEXTUREFORMAT_ASTC_12x12_FLOAT,

    pub const to_c = c_enum_conversions(GpuTextureFormat, C.SDL_GPUTextureFormat).to_c;
    pub const from_c = c_enum_conversions(GpuTextureFormat, C.SDL_GPUTextureFormat).from_c;

    pub fn texel_block_size(self: GpuTextureFormat) u32 {
        return C.SDL_GPUTextureFormatTexelBlockSize(self.to_c());
    }
    pub fn calculate_texture_size(self: GpuTextureFormat, size: Vec2u, depth_or_layer_count: u32) u32 {
        return C.SDL_CalculateGPUTextureFormatSize(self.to_c(), size.x, size.y, depth_or_layer_count);
    }

    pub fn is_depth_format(self: GpuTextureFormat) bool {
        return switch (self) {
            .D16_UNORM,
            .D24_UNORM,
            .D32_FLOAT,
            .D24_UNORM_S8_UINT,
            .D32_FLOAT_S8_UINT,
            => true,
            else => false,
        };
    }
    pub fn has_depth_stencil(self: GpuTextureFormat) bool {
        return switch (self) {
            .D24_UNORM_S8_UINT,
            .D32_FLOAT_S8_UINT,
            => true,
            else => false,
        };
    }

    pub fn struct_type(comptime format: GpuTextureFormat) type {
        return switch (comptime format) {
            .A8_UNORM => ColorBase(u8, .A),
            .R8_UNORM, .R8_UINT => ColorBase(u8, .R),
            .R8G8_UNORM, .R8G8_UINT => ColorBase(u8, .RG),
            .R8G8B8A8_UNORM, .R8G8B8A8_UINT, .R8G8B8A8_UNORM_SRGB => ColorBase(u8, .RGBA),
            .R16_UNORM, .R16_UINT => ColorBase(u16, .R),
            .R16G16_UNORM, .R16G16_UINT => ColorBase(u16, .RG),
            .R16G16B16A16_UNORM, .R16G16B16A16_UINT => ColorBase(u16, .RGBA),
            .R10G10B10A2_UNORM => PixelStruct.Opaque32,
            .B5G6R5_UNORM => PixelStruct.Opaque16,
            .B5G5R5A1_UNORM => PixelStruct.Opaque16,
            .B4G4R4A4_UNORM => PixelStruct.Opaque16,
            .B8G8R8A8_UNORM, .B8G8R8A8_UNORM_SRGB => ColorBase(u8, .BGRA),

            .R8_SNORM => ColorBase(i8, .R),
            .R8G8_SNORM => ColorBase(i8, .RG),
            .R8G8B8A8_SNORM => ColorBase(i8, .RGBA),
            .R16_SNORM => ColorBase(i16, .R),
            .R16G16_SNORM => ColorBase(i16, .RG),
            .R16G16B16A16_SNORM => ColorBase(i16, .RGBA),

            .R16_FLOAT => ColorBase(f16, .R),
            .R16G16_FLOAT => ColorBase(f16, .RG),
            .R16G16B16A16_FLOAT => ColorBase(f16, .RGBA),
            .R32_FLOAT => ColorBase(f32, .R),
            .R32G32_FLOAT => ColorBase(f32, .RG),
            .R32G32B32A32_FLOAT => ColorBase(f32, .RGBA),
            .R11G11B10_UFLOAT => PixelStruct.Opaque32,

            .R32_UINT => ColorBase(u32, .R),
            .R32G32_UINT => ColorBase(u32, .RG),
            .R32G32B32A32_UINT => ColorBase(u32, .RGBA),

            .R8_INT => ColorBase(i8, .R),
            .R8G8_INT => ColorBase(i8, .RG),
            .R8G8B8A8_INT => ColorBase(i8, .RGBA),
            .R16_INT => ColorBase(i16, .R),
            .R16G16_INT => ColorBase(i16, .RG),
            .R16G16B16A16_INT => ColorBase(i16, .RGBA),
            .R32_INT => ColorBase(i32, .R),
            .R32G32_INT => ColorBase(i32, .RG),
            .R32G32B32A32_INT => ColorBase(i32, .RGBA),

            .D16_UNORM => PixelStruct.D_U_16,
            .D24_UNORM => PixelStruct.Opaque24,
            .D32_FLOAT => PixelStruct.D_F_32,
            .D24_UNORM_S8_UINT => PixelStruct.Opaque32,

            else => assert_unreachable(@src(), "format `{s}` has no defined struct layout", .{@tagName(format)}),
        };
    }

    pub fn to_pixel_format(self: GpuTextureFormat) PixelFormat {
        return PixelFormat.from_c(C.SDL_GetPixelFormatFromGPUTextureFormat(self.to_c()));
    }
};

pub const GpuTextureUsageFlags = Root.Flags.SingleBitFlags(.TAGS_ARE_FLAG_VALUES, enum(c_uint) {
    SAMPLE = C.SDL_GPU_TEXTUREUSAGE_SAMPLER,
    COLOR_TARGET = C.SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
    DEPTH_STENCIL_TARGET = C.SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
    GRAPHICS_STORAGE_READ = C.SDL_GPU_TEXTUREUSAGE_GRAPHICS_STORAGE_READ,
    COMPUTE_STORAGE_READ = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_READ,
    COMPUTE_STORAGE_WRITE = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_WRITE,
    COMPUTE_STORAGE_SIMULTANEOUS_READ_WRITE = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_SIMULTANEOUS_READ_WRITE,
});
// pub const GpuTextureUsageFlags = Flags(enum(u32) {
//     SAMPLE = C.SDL_GPU_TEXTUREUSAGE_SAMPLER,
//     COLOR_TARGET = C.SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
//     DEPTH_STENCIL_TARGET = C.SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
//     GRAPHICS_STORAGE_READ = C.SDL_GPU_TEXTUREUSAGE_GRAPHICS_STORAGE_READ,
//     COMPUTE_STORAGE_READ = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_READ,
//     COMPUTE_STORAGE_WRITE = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_WRITE,
//     COMPUTE_STORAGE_SIMULTANEOUS_READ_WRITE = C.SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_SIMULTANEOUS_READ_WRITE,
// }, null);

pub const GpuTextureType = enum(c_uint) {
    _2D = C.SDL_GPU_TEXTURETYPE_2D,
    _2D_ARRAY = C.SDL_GPU_TEXTURETYPE_2D_ARRAY,
    _3D = C.SDL_GPU_TEXTURETYPE_3D,
    CUBE = C.SDL_GPU_TEXTURETYPE_CUBE,
    CUBE_ARRAY = C.SDL_GPU_TEXTURETYPE_CUBE_ARRAY,

    pub const to_c = c_enum_conversions(GpuTextureType, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuTextureType, c_uint).from_c;
};

pub const GpuSampleCount = enum(c_uint) {
    _1 = C.SDL_GPU_SAMPLECOUNT_1,
    _2 = C.SDL_GPU_SAMPLECOUNT_2,
    _4 = C.SDL_GPU_SAMPLECOUNT_4,
    _8 = C.SDL_GPU_SAMPLECOUNT_8,

    pub const to_c = c_enum_conversions(GpuSampleCount, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuSampleCount, c_uint).from_c;
};

pub const GpuCubeMapFace = enum(c_uint) {
    POSITIVE_X = C.SDL_GPU_CUBEMAPFACE_POSITIVEX,
    NEGATIVE_X = C.SDL_GPU_CUBEMAPFACE_NEGATIVEX,
    POSITIVE_Y = C.SDL_GPU_CUBEMAPFACE_POSITIVEY,
    NEGATIVE_Y = C.SDL_GPU_CUBEMAPFACE_NEGATIVEY,
    POSITIVE_Z = C.SDL_GPU_CUBEMAPFACE_POSITIVEZ,
    NEGATIVE_Z = C.SDL_GPU_CUBEMAPFACE_NEGATIVEZ,

    pub const to_c = c_enum_conversions(GpuCubeMapFace, c_uint).to_c;
    pub const from_c = c_enum_conversions(GpuCubeMapFace, c_uint).from_c;
};

pub const GpuBufferUsageFlags = Root.Flags.SingleBitFlags(.TAGS_ARE_FLAG_VALUES, enum(u32) {
    VERTEX = C.SDL_GPU_BUFFERUSAGE_VERTEX,
    INDEX = C.SDL_GPU_BUFFERUSAGE_INDEX,
    INDIRECT = C.SDL_GPU_BUFFERUSAGE_INDIRECT,
    GRAPHICS_STORAGE_READ = C.SDL_GPU_BUFFERUSAGE_GRAPHICS_STORAGE_READ,
    COMPUTE_STORAGE_READ = C.SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_READ,
    COMPUTE_STORAGE_WRITE = C.SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_WRITE,
});
pub const GpuShaderFormatFlags = Root.Flags.SingleBitFlags(.TAGS_ARE_FLAG_VALUES, enum(c_uint) {
    INVALID = C.SDL_GPU_SHADERFORMAT_INVALID,
    PRIVATE = C.SDL_GPU_SHADERFORMAT_PRIVATE,
    SPIRV = C.SDL_GPU_SHADERFORMAT_SPIRV,
    DXBC = C.SDL_GPU_SHADERFORMAT_DXBC,
    DXIL = C.SDL_GPU_SHADERFORMAT_DXIL,
    MSL = C.SDL_GPU_SHADERFORMAT_MSL,
    METALLIB = C.SDL_GPU_SHADERFORMAT_METALLIB,
});
pub const GpuColorComponentFlags = Root.Flags.SingleBitFlags(.TAGS_ARE_FLAG_VALUES, enum(u8) {
    R = C.SDL_GPU_COLORCOMPONENT_R,
    G = C.SDL_GPU_COLORCOMPONENT_G,
    B = C.SDL_GPU_COLORCOMPONENT_B,
    A = C.SDL_GPU_COLORCOMPONENT_A,
});
pub const Mem = struct {
    pub inline fn malloc(bytes: usize) ?*anyopaque {
        return C.SDL_malloc(bytes);
    }
    pub inline fn calloc(element_count: usize, element_size: usize) ?*anyopaque {
        return C.SDL_calloc(element_count, element_size);
    }
    pub inline fn realloc(mem: ?*anyopaque, new_bytes: usize) ?*anyopaque {
        return C.SDL_realloc(mem, new_bytes);
    }
    pub inline fn free(mem: ?*anyopaque) void {
        return C.SDL_free(mem);
    }
    pub inline fn aligned_alloc(alignment: usize, bytes: usize) ?*anyopaque {
        return C.SDL_aligned_alloc(alignment, bytes);
    }
    pub inline fn aligned_free(mem: ?*anyopaque) void {
        return C.SDL_aligned_free(mem);
    }
    pub inline fn get_allocation_count() c_int {
        return C.SDL_GetNumAllocations();
    }
    pub inline fn get_original_allocation_funcs() MemoryFuncs {
        var funcs: MemoryFuncs = undefined;
        C.SDL_GetOriginalMemoryFunctions(&funcs.malloc_fn, &funcs.calloc_fn, &funcs.realloc_fn, &funcs.free_fn);
        return funcs;
    }
    pub inline fn get_allocation_funcs() MemoryFuncs {
        var funcs: MemoryFuncs = undefined;
        C.SDL_GetMemoryFunctions(&funcs.malloc_fn, &funcs.calloc_fn, &funcs.realloc_fn, &funcs.free_fn);
        return funcs;
    }
    pub inline fn set_allocation_funcs(funcs: MemoryFuncs) Error!void {
        return ok_or_fail_err(C.SDL_SetMemoryFunctions(funcs.malloc_fn, funcs.calloc_fn, funcs.realloc_fn, funcs.free_fn));
    }
};

pub const MallocFunc = fn (usize) callconv(.c) ?*anyopaque;
pub const CallocFunc = fn (usize, usize) callconv(.c) ?*anyopaque;
pub const ReallocFunc = fn (?*anyopaque, usize) callconv(.c) ?*anyopaque;
pub const FreeFunc = fn (?*anyopaque) callconv(.c) void;

pub const MemoryFuncs = struct {
    malloc_fn: ?*const MallocFunc,
    calloc_fn: ?*const CallocFunc,
    realloc_fn: ?*const ReallocFunc,
    free_fn: ?*const FreeFunc,
};

pub const Environment = opaque {
    pub const to_c_ptr = c_opaque_conversions(Environment, C.SDL_Environment).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Environment, C.SDL_Environment).from_c_ptr;

    pub inline fn get_environment() Error!*Environment {
        return ptr_cast_or_null_err(*Environment, C.SDL_GetEnvironment());
    }
    pub inline fn create_environment(populate_with_env: bool) Error!*Environment {
        return ptr_cast_or_null_err(*Environment, C.SDL_CreateEnvironment(populate_with_env));
    }
    pub inline fn get_variable(self: *Environment, var_name: [*:0]const u8) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetEnvironmentVariable(self.to_c_ptr(), var_name));
    }
    pub inline fn get_all_variables(self: *Environment) Error!EnvironmentVariables {
        const ptr = try ptr_cast_or_null_err([*:null]?[*:0]u8, C.SDL_GetEnvironmentVariables(self.to_c_ptr()));
        return EnvironmentVariables{
            .vars = ptr,
        };
    }
    pub inline fn set_variable(self: *Environment, var_name: [*:0]const u8, value: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetEnvironmentVariable(self.to_c_ptr(), var_name, value));
    }
    pub inline fn unset_variable(self: *Environment, var_name: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_UnsetEnvironmentVariable(self.to_c_ptr(), var_name));
    }
    pub inline fn destroy(self: *Environment) void {
        return C.SDL_DestroyEnvironment(self.to_c_ptr());
    }
    pub inline fn get_env_variable(var_name: [*:0]const u8) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_getenv(var_name));
    }
    pub inline fn get_env_variable_unsafe(var_name: [*:0]const u8) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_getenv_unsafe(var_name));
    }
    pub inline fn set_env_variable_unsafe(var_name: [*:0]const u8, value: [*:0]const u8, overwrite: bool) Error!void {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_setenv_unsafe(var_name, value, @intCast(@intFromBool(overwrite))));
    }
    pub inline fn unset_env_variable_unsafe(var_name: [*:0]const u8) Error!void {
        return greater_than_or_equal_to_zero_or_fail_err(C.SDL_unsetenv_unsafe(var_name));
    }
};

pub const EnvironmentVariables = struct {
    vars: [*:null]?[*:0]u8,

    pub fn free(self: *EnvironmentVariables) void {
        Mem.free(@ptrCast(self.vars));
    }
};

pub const HintPriority = enum(C.SDL_HintPriority) {
    DEFAULT = C.SDL_HINT_DEFAULT,
    NORMAL = C.SDL_HINT_NORMAL,
    OVERRIDE = C.SDL_HINT_OVERRIDE,

    pub const to_c = c_enum_conversions(HintPriority, C.SDL_HintPriority).to_c;
    pub const from_c = c_enum_conversions(HintPriority, C.SDL_HintPriority).from_c;
};

pub const HintChangeCallback = fn (userdata: ?*anyopaque, hint_name: ?[*:0]const u8, old_value: ?[*:0]const u8, new_value: ?[*:0]const u8) callconv(.c) void;
pub const MainThreadCallback = fn (userdata: ?*anyopaque) callconv(.c) void;

pub const App = struct {
    pub fn init(init_flags: InitFlags) Error!void {
        return ok_or_fail_err(C.SDL_Init(init_flags.raw));
    }
    pub fn init_subsystems(init_flags: InitFlags) Error!void {
        return ok_or_fail_err(C.SDL_InitSubSystem(init_flags.raw));
    }
    pub fn quit_subsystems(init_flags: InitFlags) Error!void {
        C.SDL_QuitSubSystem(init_flags.raw);
    }
    pub fn init_state(subsystem_filter: InitFlags) InitFlags {
        return InitFlags.from_raw(C.SDL_WasInit(subsystem_filter.raw));
    }
    pub fn set_hint(hint_name: [*:0]const u8, hint_value: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetHint(hint_name, hint_value));
    }
    pub fn set_hint_with_priority(hint_name: [*:0]const u8, hint_value: [*:0]const u8, priority: HintPriority) Error!void {
        return ok_or_fail_err(C.SDL_SetHintWithPriority(hint_name, hint_value, priority.to_c()));
    }
    pub fn set_hint_to_default(hint_name: [*:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_ResetHint(hint_name));
    }
    pub fn quit() void {
        C.SDL_Quit();
    }
    pub fn run_callback_on_main_thread(callback: *const MainThreadCallback, userdata: ?*anyopaque, wait_for_completion: bool) Error!void {
        return ok_or_fail_err(C.SDL_RunOnMainThread(callback, userdata, wait_for_completion));
    }
    pub fn this_thread_is_main_thread() bool {
        return C.SDL_IsMainThread();
    }
    pub fn set_all_hint_to_default() void {
        C.SDL_ResetHints();
    }
    pub fn get_hint_value(hint_name: [*:0]const u8) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetHint(hint_name));
    }
    pub fn get_hint_bool_or_fallback(hint_name: [*:0]const u8, return_if_null: bool) bool {
        return C.SDL_GetHintBoolean(hint_name, return_if_null);
    }
    pub fn add_hint_change_callback(hint_name: [*:0]const u8, callback: *const HintChangeCallback, userdata: ?*anyopaque) Error!void {
        return ok_or_fail_err(C.SDL_AddHintCallback(hint_name, callback, userdata));
    }
    pub fn remove_hint_change_callback(hint_name: [*:0]const u8, callback: *const HintChangeCallback, userdata: ?*anyopaque) void {
        C.SDL_RemoveHintCallback(hint_name, callback, userdata);
    }
    pub fn sdl_main(arg_count: c_int, arg_list: ?[*:null]?[*:0]u8) c_int {
        return C.SDL_main(arg_count, @ptrCast(@alignCast(arg_list)));
    }
    pub fn set_main_ready() void {
        C.SDL_SetMainReady();
    }
    pub fn run_app(arg_count: c_int, arg_list: ?[*:null]?[*:0]u8, main_func: *const AppMainFunc) c_int {
        return C.SDL_RunApp(arg_count, @ptrCast(@alignCast(arg_list)), @ptrCast(main_func), null);
    }
    pub fn run_app_with_callbacks(arg_count: c_int, arg_list: ?[*:null]?[*:0]u8, init_func: *const AppInitFunc, update_func: *const AppUpdateFunc, event_func: *const AppEventFunc, quit_func: *const AppQuitFunc) c_int {
        return C.SDL_EnterAppMainCallbacks(arg_count, @ptrCast(@alignCast(arg_list)), @ptrCast(init_func), @ptrCast(update_func), @ptrCast(event_func), @ptrCast(quit_func));
    }
    pub fn GDK_suspend_complete() void {
        C.SDL_GDKSuspendComplete();
    }
    pub fn get_error_details() [*:0]const u8 {
        return C.SDL_GetError();
    }
    pub inline fn set_out_of_memory_error() Error {
        _ = C.SDL_OutOfMemory();
        return Error.SDL_out_of_memory;
    }
    pub inline fn set_error(fmt: [*:0]const u8, args: anytype) Error {
        _ = @call(.auto, C.SDL_SetError, .{fmt} ++ args);
        return Error.SDL_custom_error;
    }
    pub inline fn clear_error() void {
        _ = C.SDL_ClearError();
    }
    pub fn set_metadata(app_name: [:0]const u8, app_version: [:0]const u8, app_identifier: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetAppMetadata(app_name.ptr, app_version.ptr, app_identifier.ptr));
    }
    pub fn set_metadata_property(prop_name: [:0]const u8, prop_val: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetAppMetadataProperty(prop_name.ptr, prop_val.ptr));
    }
    pub fn get_metadata_property(prop_name: [:0]const u8) Error![*:0]const u8 {
        return ptr_cast_or_null_err([*:0]const u8, C.SDL_GetAppMetadataProperty(prop_name.ptr));
    }
    pub fn set_assertion_handler(handler: *const AssertionHandler, userdata: ?*anyopaque) void {
        C.SDL_SetAssertionHandler(@ptrCast(handler), userdata);
    }
    pub fn clear_assertion_handler() void {
        C.SDL_SetAssertionHandler(null, null);
    }
    pub fn get_default_assertion_handler() *const AssertionHandler {
        return @ptrCast(C.SDL_GetDefaultAssertionHandler().?);
    }
    pub fn get_assertion_handler_and_userdata() AssertionHandlerReturn {
        var handler: AssertionHandlerReturn = undefined;
        handler.func = @ptrCast(C.SDL_GetAssertionHandler(&handler.userdata).?);
        return handler;
    }
    pub fn get_assertion_report() ?*const AssertData {
        return @ptrCast(C.SDL_GetAssertionReport());
    }
    pub fn reset_assertion_reports() void {
        C.SDL_ResetAssertionReport();
    }

    pub const Props = struct {
        pub const NAME = Property.new(.STRING, C.SDL_PROP_APP_METADATA_NAME_STRING);
        pub const VERSION = Property.new(.STRING, C.SDL_PROP_APP_METADATA_VERSION_STRING);
        pub const IDENTIFIER = Property.new(.STRING, C.SDL_PROP_APP_METADATA_IDENTIFIER_STRING);
        pub const CREATOR = Property.new(.STRING, C.SDL_PROP_APP_METADATA_CREATOR_STRING);
        pub const COPYRIGHT = Property.new(.STRING, C.SDL_PROP_APP_METADATA_COPYRIGHT_STRING);
        pub const URL = Property.new(.STRING, C.SDL_PROP_APP_METADATA_URL_STRING);
        pub const APP_TYPE = Property.new(.STRING, C.SDL_PROP_APP_METADATA_TYPE_STRING);
    };

    pub fn set_error_v(fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) bool {
        return C.SDL_SetErrorV(fmt.ptr, @ptrCast(ap));
    }
};

pub const AppMainFunc = fn (arg_count: c_int, arg_list: ?[*:null]?[*:0]u8) callconv(.c) c_int;
pub const AppInitFunc = fn (app_state: ?*?*anyopaque, arg_count: c_int, arg_list: ?[*:null]?[*:0]u8) callconv(.c) AppResult;
pub const AppUpdateFunc = fn (app_state: ?*anyopaque) callconv(.c) AppResult;
pub const AppEventFunc = fn (app_state: ?*anyopaque, event: ?*Event) callconv(.c) AppResult;
pub const AppQuitFunc = fn (app_state: ?*anyopaque, quit_process_state: AppResult) callconv(.c) void;

pub const Sandbox = enum(C.SDL_Sandbox) {
    NONE = C.SDL_SANDBOX_NONE,
    UNKNOWN_CONTAINER = C.SDL_SANDBOX_UNKNOWN_CONTAINER,
    FLATPAK = C.SDL_SANDBOX_FLATPAK,
    SNAP = C.SDL_SANDBOX_SNAP,
    MACOS = C.SDL_SANDBOX_MACOS,

    pub const to_c = c_enum_conversions(Sandbox, C.SDL_Sandbox).to_c;
    pub const from_c = c_enum_conversions(Sandbox, C.SDL_Sandbox).from_c;

    pub fn get() Sandbox {
        return Sandbox.from_c(C.SDL_GetSandbox());
    }
};

pub const SharedObject = opaque {
    pub const to_c_ptr = c_opaque_conversions(SharedObject, C.SDL_SharedObject).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SharedObject, C.SDL_SharedObject).from_c_ptr;
    pub fn load(path: [:0]const u8) Error!*SharedObject {
        return ptr_cast_or_fail_err(*SharedObject, C.SDL_LoadObject(path.ptr));
    }
    pub fn load_function(self: *SharedObject, function_name: [:0]const u8) Error!FunctionPointer {
        const ptr = C.SDL_LoadFunction(self.to_c_ptr(), function_name.ptr);
        if (ptr == null) return Error.SDL_null_value;
        return ptr;
    }
    pub fn unload(self: *SharedObject) void {
        C.SDL_UnloadObject(self.to_c_ptr());
    }
};

pub const FunctionPointer = ?*const fn () callconv(.c) void;

pub const Locale = extern struct {
    language: ?[*:0]const u8 = null,
    country: ?[*:0]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(Locale, C.SDL_Locale).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Locale, C.SDL_Locale).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(Locale, C.SDL_Locale).to_c;
    pub const from_c = c_non_opaque_conversions(Locale, C.SDL_Locale).from_c;

    pub fn get_preferred() Error!PreferredLocaleList {
        var count: c_int = 0;
        const ptr = C.SDL_GetPreferredLocales(&count);
        if (ptr == null) return Error.SDL_null_value;
        return .{ .list = @ptrCast(ptr[0..@intCast(count)]) };
    }
};
pub const PreferredLocaleList = struct {
    list: []*const Locale,

    pub fn free(self: PreferredLocaleList) void {
        Mem.free(@ptrCast(self.list.ptr));
    }
};

pub const LogCategory = enum(C.SDL_LogCategory) {
    APPLICATION = C.SDL_LOG_CATEGORY_APPLICATION,
    ERROR = C.SDL_LOG_CATEGORY_ERROR,
    ASSERT = C.SDL_LOG_CATEGORY_ASSERT,
    SYSTEM = C.SDL_LOG_CATEGORY_SYSTEM,
    AUDIO = C.SDL_LOG_CATEGORY_AUDIO,
    VIDEO = C.SDL_LOG_CATEGORY_VIDEO,
    RENDER = C.SDL_LOG_CATEGORY_RENDER,
    INPUT = C.SDL_LOG_CATEGORY_INPUT,
    TEST = C.SDL_LOG_CATEGORY_TEST,
    GPU = C.SDL_LOG_CATEGORY_GPU,
    _,
    pub const CUSTOM_START = C.SDL_LOG_CATEGORY_CUSTOM;

    pub const to_c = c_enum_conversions(LogCategory, C.SDL_LogCategory).to_c;
    pub const from_c = c_enum_conversions(LogCategory, C.SDL_LogCategory).from_c;

    pub fn custom(tag_val: C.SDL_LogCategory) LogCategory {
        assert_with_reason(tag_val >= CUSTOM_START, @src(), "custom log categories must have a tag value greater than or equal to {d}", .{CUSTOM_START});
        return LogCategory.from_c(tag_val);
    }
};

pub const LogPriority = enum(C.SDL_LogPriority) {
    INVALID = C.SDL_LOG_PRIORITY_INVALID,
    TRACE = C.SDL_LOG_PRIORITY_TRACE,
    VERBOSE = C.SDL_LOG_PRIORITY_VERBOSE,
    DEBUG = C.SDL_LOG_PRIORITY_DEBUG,
    INFO = C.SDL_LOG_PRIORITY_INFO,
    WARN = C.SDL_LOG_PRIORITY_WARN,
    ERROR = C.SDL_LOG_PRIORITY_ERROR,
    CRITICAL = C.SDL_LOG_PRIORITY_CRITICAL,

    pub const COUNT = C.SDL_LOG_PRIORITY_COUNT;

    pub const to_c = c_enum_conversions(LogPriority, C.SDL_LogPriority).to_c;
    pub const from_c = c_enum_conversions(LogPriority, C.SDL_LogPriority).from_c;
};

pub const Logging = struct {
    pub fn set_all_priorities(priority: LogPriority) void {
        C.SDL_SetLogPriorities(priority.to_c());
    }
    pub fn set_priority(category: LogCategory, priority: LogPriority) void {
        C.SDL_SetLogPriority(@as(c_int, @intCast(category.to_c())), priority.to_c());
    }
    pub fn get_priority(category: LogCategory) LogPriority {
        return LogPriority.from_c(C.SDL_GetLogPriority(@as(c_int, @intCast(category.to_c()))));
    }
    pub fn reset_priorities() void {
        C.SDL_ResetLogPriorities();
    }
    pub fn set_priority_prefix(priority: LogPriority, prefix: [:0]const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetLogPriorityPrefix(priority.to_c(), prefix.ptr));
    }

    pub fn write(comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_Log, .{fmt.ptr} ++ args);
    }
    pub fn trace(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogTrace, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn verbose(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogVerbose, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn debug(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogDebug, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn info(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogInfo, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn warn(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogWarn, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn err(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogError, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn critical(category: LogCategory, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogCritical, .{ @as(c_int, @intCast(category.to_c())), fmt.ptr } ++ args);
    }
    pub fn message(category: LogCategory, priority: LogPriority, comptime fmt: [:0]const u8, args: anytype) void {
        @call(.auto, C.SDL_LogMessage, .{ @as(c_int, @intCast(category.to_c())), priority.to_c(), fmt.ptr } ++ args);
    }

    pub fn get_default_output_function() ?*const LogOutputFunction {
        return @ptrCast(C.SDL_GetDefaultLogOutputFunction());
    }
    pub fn get_output_function(userdata: ?*?*anyopaque) ?*const LogOutputFunction {
        var callback: C.SDL_LogOutputFunction = null;
        C.SDL_GetLogOutputFunction(&callback, @ptrCast(userdata));
        return @ptrCast(callback);
    }
    pub fn set_output_function(callback: ?*const LogOutputFunction, userdata: ?*anyopaque) void {
        C.SDL_SetLogOutputFunction(@ptrCast(callback), userdata);
    }

    pub fn message_v(category: LogCategory, priority: LogPriority, fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) void {
        C.SDL_LogMessageV(@as(c_int, @intCast(category.to_c())), priority.to_c(), fmt.ptr, @ptrCast(ap));
    }
};

pub const LogOutputFunction = fn (userdata: ?*anyopaque, category: c_int, priority: LogPriority, message: [*:0]const u8) callconv(.c) void;

pub const LogHandlerFunc = fn (userdata: ?*anyopaque, msg_category: c_int, msg_priority: LogPriority, msg: [*:0]const u8) callconv(.c) void;

pub const AssertionHandlerReturn = struct {
    func: *const AssertionHandler,
    userdata: ?*anyopaque,
};

pub const MessageBoxFlags = Root.Flags.SimpleFlags(u32, enum(u32) {
    ERROR = C.SDL_MESSAGEBOX_ERROR,
    WARNING = C.SDL_MESSAGEBOX_WARNING,
    INFORMATION = C.SDL_MESSAGEBOX_INFORMATION,
    BUTTONS_LEFT_TO_RIGHT = C.SDL_MESSAGEBOX_BUTTONS_LEFT_TO_RIGHT,
    BUTTONS_RIGHT_TO_LEFT = C.SDL_MESSAGEBOX_BUTTONS_RIGHT_TO_LEFT,
    _,
});

pub const MessageBoxButtonFlags = Root.Flags.SimpleFlags(u32, enum(u32) {
    RETURN_KEY_DEFAULT = C.SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT,
    ESCAPE_KEY_DEFAULT = C.SDL_MESSAGEBOX_BUTTON_ESCAPEKEY_DEFAULT,
    _,
});

pub const MessageBoxButtonData = extern struct {
    flags: MessageBoxButtonFlags = .{},
    button_id: c_int = 0,
    text: ?[*:0]const u8 = null,
};

pub const MessageBoxColorSlot = enum(C.SDL_MessageBoxColorType) {
    BACKGROUND = C.SDL_MESSAGEBOX_COLOR_BACKGROUND,
    TEXT = C.SDL_MESSAGEBOX_COLOR_TEXT,
    BUTTON_BORDER = C.SDL_MESSAGEBOX_COLOR_BUTTON_BORDER,
    BUTTON_BACKGROUND = C.SDL_MESSAGEBOX_COLOR_BUTTON_BACKGROUND,
    BUTTON_SELECTED = C.SDL_MESSAGEBOX_COLOR_BUTTON_SELECTED,

    pub const COUNT = C.SDL_MESSAGEBOX_COLOR_COUNT;

    pub const to_c = c_enum_conversions(MessageBoxColorSlot, C.SDL_MessageBoxColorType).to_c;
    pub const from_c = c_enum_conversions(MessageBoxColorSlot, C.SDL_MessageBoxColorType).from_c;
};

pub const MessageBoxColorScheme = extern struct {
    colors: [5]ColorRGB = @splat(ColorRGB.new(.{ .R = 0, .G = 0, .B = 0 })),

    pub const to_c_ptr = c_non_opaque_conversions(MessageBoxColorScheme, C.SDL_MessageBoxColorScheme).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MessageBoxColorScheme, C.SDL_MessageBoxColorScheme).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MessageBoxColorScheme, C.SDL_MessageBoxColorScheme).to_c;
    pub const from_c = c_non_opaque_conversions(MessageBoxColorScheme, C.SDL_MessageBoxColorScheme).from_c;
};

pub const MessageBoxData = extern struct {
    flags: MessageBoxFlags = .{},
    window: ?*Window = null,
    title: ?[*:0]const u8 = null,
    message: ?[*:0]const u8 = null,
    num_buttons: c_int = 0,
    buttons: ?[*]const MessageBoxButtonData = null,
    color_scheme: ?*const MessageBoxColorScheme = null,

    pub const to_c_ptr = c_non_opaque_conversions(MessageBoxData, C.SDL_MessageBoxData).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MessageBoxData, C.SDL_MessageBoxData).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(MessageBoxData, C.SDL_MessageBoxData).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(MessageBoxData, C.SDL_MessageBoxData).to_c;
    pub const from_c = c_non_opaque_conversions(MessageBoxData, C.SDL_MessageBoxData).from_c;

    pub fn show(self: *const MessageBoxData) Error!c_int {
        var button_id: c_int = 0;
        try ok_or_fail_err(C.SDL_ShowMessageBox(self.to_c_ptr_const(), &button_id));
        return button_id;
    }
    pub fn show_simple(flags: MessageBoxFlags, title: [:0]const u8, message: [:0]const u8, window: ?*Window) Error!void {
        const window_ptr: ?*C.SDL_Window = if (window) |w| w.to_c_ptr() else null;
        return ok_or_fail_err(C.SDL_ShowSimpleMessageBox(flags.raw, title.ptr, message.ptr, window_ptr));
    }
};

pub const MetalView = opaque {
    pub fn create(window: *Window) Error!*MetalView {
        return ptr_cast_or_fail_err(*MetalView, C.SDL_Metal_CreateView(window.to_c_ptr()));
    }
    pub fn destroy(self: *MetalView) void {
        C.SDL_Metal_DestroyView(@ptrCast(self));
    }
    pub fn get_layer(self: *MetalView) ?*anyopaque {
        return C.SDL_Metal_GetLayer(@ptrCast(self));
    }
};

pub const AssertState = enum(C.SDL_AssertState) {
    RETRY = C.SDL_ASSERTION_RETRY,
    BREAK = C.SDL_ASSERTION_BREAK,
    ABORT = C.SDL_ASSERTION_ABORT,
    IGNORE = C.SDL_ASSERTION_IGNORE,
    ALWAYS_IGNORE = C.SDL_ASSERTION_ALWAYS_IGNORE,

    pub const to_c = c_enum_conversions(AssertState, C.SDL_AssertState).to_c;
    pub const from_c = c_enum_conversions(AssertState, C.SDL_AssertState).from_c;
};

pub const AssertData = extern struct {
    always_ignore: bool = false,
    trigger_count: c_uint = 0,
    condition_code: ?[*:0]const u8 = null,
    filename: ?[*:0]const u8 = null,
    line_num: c_int = 0,
    function_name: ?[*:0]const u8 = null,
    next: ?*const AssertData = null,

    pub const to_c_ptr = c_non_opaque_conversions(AssertData, C.SDL_AssertData).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AssertData, C.SDL_AssertData).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AssertData, C.SDL_AssertData).to_c;
    pub const from_c = c_non_opaque_conversions(AssertData, C.SDL_AssertData).from_c;
};

pub const AssertionHandler = fn (assert_data: *C.SDL_AssertData, userdata: ?*anyopaque) callconv(.c) C.SDL_AssertState;

pub const Process = opaque {
    pub const to_c_ptr = c_opaque_conversions(Process, C.SDL_Process).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Process, C.SDL_Process).from_c_ptr;
    pub const ReadResult = struct {
        bytes: OwnedBytes,
        exit_code: c_int,
    };
    pub const WaitResult = struct {
        exited: bool,
        exit_code: c_int,
    };

    pub fn create(args: []const [*:0]const u8, pipe_stdio: bool) Error!*Process {
        return ptr_cast_or_fail_err(*Process, C.SDL_CreateProcess(@ptrCast(args.ptr), pipe_stdio));
    }
    pub fn create_with_properties(properties: PropertiesID) Error!*Process {
        return ptr_cast_or_fail_err(*Process, C.SDL_CreateProcessWithProperties(properties.id));
    }
    pub fn get_properties(self: *Process) PropertiesID {
        return .{ .id = C.SDL_GetProcessProperties(self.to_c_ptr()) };
    }
    pub fn read(self: *Process) Error!ReadResult {
        var size: usize = 0;
        var exit_code: c_int = 0;
        const ptr = C.SDL_ReadProcess(self.to_c_ptr(), &size, &exit_code);
        if (ptr == null) return Error.SDL_operation_failure;
        return .{ .bytes = .{ .ptr = @ptrCast(ptr), .len = size }, .exit_code = exit_code };
    }
    pub fn get_input(self: *Process) ?*IoStream {
        return @ptrCast(C.SDL_GetProcessInput(self.to_c_ptr()));
    }
    pub fn get_output(self: *Process) ?*IoStream {
        return @ptrCast(C.SDL_GetProcessOutput(self.to_c_ptr()));
    }
    pub fn kill(self: *Process, force: bool) Error!void {
        return ok_or_fail_err(C.SDL_KillProcess(self.to_c_ptr(), force));
    }
    pub fn wait(self: *Process, block: bool) WaitResult {
        var exit_code: c_int = 0;
        return .{ .exited = C.SDL_WaitProcess(self.to_c_ptr(), block, &exit_code), .exit_code = exit_code };
    }
    pub fn destroy(self: *Process) void {
        C.SDL_DestroyProcess(self.to_c_ptr());
    }

    pub const Props = struct {
        pub const ARGS = Property.new(.POINTER, C.SDL_PROP_PROCESS_CREATE_ARGS_POINTER);
        pub const ENVIRONMENT = Property.new(.POINTER, C.SDL_PROP_PROCESS_CREATE_ENVIRONMENT_POINTER);
        pub const STD_IN_OPTIONS = Property.new(.INTEGER, C.SDL_PROP_PROCESS_CREATE_STDIN_NUMBER);
        pub const STD_IN_SOURCE = Property.new(.POINTER, C.SDL_PROP_PROCESS_CREATE_STDIN_POINTER);
        pub const STD_OUT_OPTIONS = Property.new(.INTEGER, C.SDL_PROP_PROCESS_CREATE_STDOUT_NUMBER);
        pub const STD_OUT_SOURCE = Property.new(.POINTER, C.SDL_PROP_PROCESS_CREATE_STDOUT_POINTER);
        pub const STD_ERR_OPTIONS = Property.new(.INTEGER, C.SDL_PROP_PROCESS_CREATE_STDERR_NUMBER);
        pub const STD_ERR_SOURCE = Property.new(.POINTER, C.SDL_PROP_PROCESS_CREATE_STDERR_POINTER);
        pub const SEND_STD_ERR_TO_STD_OUT = Property.new(.BOOLEAN, C.SDL_PROP_PROCESS_CREATE_STDERR_TO_STDOUT_BOOLEAN);
        pub const MAKE_BACKGROUND = Property.new(.BOOLEAN, C.SDL_PROP_PROCESS_CREATE_BACKGROUND_BOOLEAN);
        pub const PID = Property.new(.INTEGER, C.SDL_PROP_PROCESS_PID_NUMBER);
        pub const STD_IN = Property.new(.POINTER, C.SDL_PROP_PROCESS_STDIN_POINTER);
        pub const STD_OUT = Property.new(.POINTER, C.SDL_PROP_PROCESS_STDOUT_POINTER);
        pub const STD_ERR = Property.new(.POINTER, C.SDL_PROP_PROCESS_STDERR_POINTER);
        pub const BACKGROUND = Property.new(.BOOLEAN, C.SDL_PROP_PROCESS_BACKGROUND_BOOLEAN);
    };
};

pub const ProcessIO = enum(C.SDL_ProcessIO) {
    INHERITED = C.SDL_PROCESS_STDIO_INHERITED,
    NULL = C.SDL_PROCESS_STDIO_NULL,
    APP = C.SDL_PROCESS_STDIO_APP,
    REDIRECT = C.SDL_PROCESS_STDIO_REDIRECT,

    pub const to_c = c_enum_conversions(ProcessIO, C.SDL_ProcessIO).to_c;
    pub const from_c = c_enum_conversions(ProcessIO, C.SDL_ProcessIO).from_c;
};

pub const X11Event = opaque {
    pub const to_c_ptr = c_opaque_conversions(X11Event, C.XEvent).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(X11Event, C.XEvent).from_c_ptr;
};

pub const X11EventHook = fn (userdata: ?*anyopaque, event: ?*C.XEvent) callconv(.c) bool;

pub const X11 = struct {
    pub fn set_event_hook(callback: ?*const X11EventHook, userdata: ?*anyopaque) void {
        C.SDL_SetX11EventHook(@ptrCast(callback), userdata);
    }
};

pub const DateTime = extern struct {
    year: c_int = 0,
    month: c_int = 0,
    day: c_int = 0,
    hour: c_int = 0,
    minute: c_int = 0,
    second: c_int = 0,
    nanosecond: c_int = 0,
    day_of_week: c_int = 0,
    utc_offset: c_int = 0,

    pub const to_c_ptr = c_non_opaque_conversions(DateTime, C.SDL_DateTime).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(DateTime, C.SDL_DateTime).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(DateTime, C.SDL_DateTime).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(DateTime, C.SDL_DateTime).to_c;
    pub const from_c = c_non_opaque_conversions(DateTime, C.SDL_DateTime).from_c;
    pub fn to_time(self: DateTime) Error!i64 {
        var ticks: i64 = 0;
        try ok_or_fail_err(C.SDL_DateTimeToTime(self.to_c_ptr_const(), &ticks));
        return ticks;
    }
};

pub const DateFormat = enum(C.SDL_DateFormat) {
    YYYY_MM_DD = C.SDL_DATE_FORMAT_YYYYMMDD,
    DD_MM_YYYY = C.SDL_DATE_FORMAT_DDMMYYYY,
    MM_DD_YYYY = C.SDL_DATE_FORMAT_MMDDYYYY,

    pub const to_c = c_enum_conversions(DateFormat, C.SDL_DateFormat).to_c;
    pub const from_c = c_enum_conversions(DateFormat, C.SDL_DateFormat).from_c;
};

pub const TimeFormat = enum(C.SDL_TimeFormat) {
    _24_HR = C.SDL_TIME_FORMAT_24HR,
    _12_HR = C.SDL_TIME_FORMAT_12HR,

    pub const to_c = c_enum_conversions(TimeFormat, C.SDL_TimeFormat).to_c;
    pub const from_c = c_enum_conversions(TimeFormat, C.SDL_TimeFormat).from_c;
};

pub const Time = struct {
    pub fn wait_milliseconds(ms: u32) void {
        C.SDL_Delay(ms);
    }
    pub fn wait_nanoseconds(ns: u64) void {
        C.SDL_DelayNS(ns);
    }
    pub fn wait_milliseconds_precise(ms: u32) void {
        C.SDL_DelayPrecise(ms);
    }
    pub fn get_ticks_ms() u64 {
        return C.SDL_GetTicks();
    }
    pub fn get_ticks_ns() u64 {
        return C.SDL_GetTicksNS();
    }
    pub fn get_performance_counter() u64 {
        return C.SDL_GetPerformanceCounter();
    }
    pub fn get_performance_frequency() u64 {
        return C.SDL_GetPerformanceFrequency();
    }
    pub const LocalePreferences = struct {
        date_format: DateFormat,
        time_format: TimeFormat,
    };

    pub fn get_date_time_locale_preferences() Error!LocalePreferences {
        var date_format: C.SDL_DateFormat = undefined;
        var time_format: C.SDL_TimeFormat = undefined;
        try ok_or_fail_err(C.SDL_GetDateTimeLocalePreferences(&date_format, &time_format));
        return .{
            .date_format = DateFormat.from_c(date_format),
            .time_format = TimeFormat.from_c(time_format),
        };
    }
    pub fn get_current_ns() Error!i64 {
        var ticks: i64 = 0;
        try ok_or_fail_err(C.SDL_GetCurrentTime(&ticks));
        return ticks;
    }
    pub fn to_date_time(ticks: i64, local: bool) Error!DateTime {
        var result = DateTime{};
        try ok_or_fail_err(C.SDL_TimeToDateTime(ticks, result.to_c_ptr(), local));
        return result;
    }
    pub fn to_windows_ticks(ticks: i64) struct { low: u32, high: u32 } {
        var low: u32 = 0;
        var high: u32 = 0;
        C.SDL_TimeToWindows(ticks, &low, &high);
        return .{ .low = low, .high = high };
    }
    pub fn from_windows_ticks(low: u32, high: u32) i64 {
        return C.SDL_TimeFromWindows(low, high);
    }
    pub fn get_days_in_month(year: c_int, month: c_int) c_int {
        return C.SDL_GetDaysInMonth(year, month);
    }
    pub fn get_day_of_year(year: c_int, month: c_int, day: c_int) c_int {
        return C.SDL_GetDayOfYear(year, month, day);
    }
    pub fn get_day_of_week(year: c_int, month: c_int, day: c_int) c_int {
        return C.SDL_GetDayOfWeek(year, month, day);
    }

    pub fn add_timer(interval_ms: u32, callback: *const TimerCallback_MS, userdata: ?*anyopaque) Error!TimerID {
        const id = C.SDL_AddTimer(interval_ms, @ptrCast(callback), userdata);
        if (id == 0) return Error.SDL_operation_failure;
        return .{ .id = id };
    }
    pub fn add_timer_ns(interval_ns: u64, callback: *const TimerCallback_NS, userdata: ?*anyopaque) Error!TimerID {
        const id = C.SDL_AddTimerNS(interval_ns, @ptrCast(callback), userdata);
        if (id == 0) return Error.SDL_operation_failure;
        return .{ .id = id };
    }
    pub fn remove_timer(timer: TimerID) bool {
        return C.SDL_RemoveTimer(timer.id);
    }
};

pub const TimerID = extern struct {
    id: u32,
};

pub const TimerCallback_MS = fn (userdata: ?*anyopaque, timer_id: u32, current_interval: u32) callconv(.c) u32;
pub const TimerCallback_NS = fn (userdata: ?*anyopaque, timer_id: u32, current_interval: u64) callconv(.c) u64;

pub const Tray = opaque {
    pub const to_c_ptr = c_opaque_conversions(Tray, C.SDL_Tray).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Tray, C.SDL_Tray).from_c_ptr;

    pub fn update_all() void {
        C.SDL_UpdateTrays();
    }
    pub fn create(icon: *Surface, tooltip: [:0]const u8) Error!*Tray {
        return ptr_cast_or_fail_err(*Tray, C.SDL_CreateTray(icon.to_c_ptr(), tooltip.ptr));
    }
    pub fn set_icon(self: *Tray, icon: *Surface) void {
        C.SDL_SetTrayIcon(self.to_c_ptr(), icon.to_c_ptr());
    }
    pub fn set_tooltip(self: *Tray, tooltip: [:0]const u8) void {
        C.SDL_SetTrayTooltip(self.to_c_ptr(), tooltip.ptr);
    }
    pub fn create_menu(self: *Tray) Error!*TrayMenu {
        return ptr_cast_or_fail_err(*TrayMenu, C.SDL_CreateTrayMenu(self.to_c_ptr()));
    }
    pub fn get_menu(self: *Tray) Error!*TrayMenu {
        return ptr_cast_or_fail_err(*TrayMenu, C.SDL_GetTrayMenu(self.to_c_ptr()));
    }
    pub fn destroy(self: *Tray) void {
        C.SDL_DestroyTray(self.to_c_ptr());
    }
};

pub const TrayMenu = opaque {
    pub const to_c_ptr = c_opaque_conversions(TrayMenu, C.SDL_TrayMenu).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(TrayMenu, C.SDL_TrayMenu).from_c_ptr;
    pub fn get_entries(self: *TrayMenu) []const ?*const TrayEntry {
        var count: c_int = 0;
        const ptr = C.SDL_GetTrayEntries(self.to_c_ptr(), &count);
        if (ptr == null or count <= 0) return &[_]?*const TrayEntry{};
        return @ptrCast(ptr[0..@intCast(count)]);
    }
    pub fn insert_entry(self: *TrayMenu, position: c_int, label: ?[:0]const u8, flags: TrayEntryFlags) Error!*TrayEntry {
        const label_ptr: ?[*:0]const u8 = if (label) |l| l.ptr else null;
        return ptr_cast_or_fail_err(*TrayEntry, C.SDL_InsertTrayEntryAt(self.to_c_ptr(), position, label_ptr, flags.raw));
    }
    pub fn get_parent_entry(self: *TrayMenu) ?*TrayEntry {
        return @ptrCast(C.SDL_GetTrayMenuParentEntry(self.to_c_ptr()));
    }
    pub fn get_parent_tray(self: *TrayMenu) ?*Tray {
        return @ptrCast(C.SDL_GetTrayMenuParentTray(self.to_c_ptr()));
    }
};

pub const TrayEntry = opaque {
    pub const to_c_ptr = c_opaque_conversions(TrayEntry, C.SDL_TrayEntry).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(TrayEntry, C.SDL_TrayEntry).from_c_ptr;
    pub fn create_submenu(self: *TrayEntry) Error!*TrayMenu {
        return ptr_cast_or_fail_err(*TrayMenu, C.SDL_CreateTraySubmenu(self.to_c_ptr()));
    }
    pub fn get_submenu(self: *TrayEntry) Error!*TrayMenu {
        return ptr_cast_or_fail_err(*TrayMenu, C.SDL_GetTraySubmenu(self.to_c_ptr()));
    }
    pub fn remove(self: *TrayEntry) void {
        C.SDL_RemoveTrayEntry(self.to_c_ptr());
    }
    pub fn set_label(self: *TrayEntry, label: [:0]const u8) void {
        C.SDL_SetTrayEntryLabel(self.to_c_ptr(), label.ptr);
    }
    pub fn get_label(self: *TrayEntry) ?[*:0]const u8 {
        return @ptrCast(C.SDL_GetTrayEntryLabel(self.to_c_ptr()));
    }
    pub fn set_checked(self: *TrayEntry, checked: bool) void {
        C.SDL_SetTrayEntryChecked(self.to_c_ptr(), checked);
    }
    pub fn is_checked(self: *TrayEntry) bool {
        return C.SDL_GetTrayEntryChecked(self.to_c_ptr());
    }
    pub fn set_enabled(self: *TrayEntry, enabled: bool) void {
        C.SDL_SetTrayEntryEnabled(self.to_c_ptr(), enabled);
    }
    pub fn is_enabled(self: *TrayEntry) bool {
        return C.SDL_GetTrayEntryEnabled(self.to_c_ptr());
    }
    pub fn set_callback(self: *TrayEntry, callback: ?*const TrayCallback, userdata: ?*anyopaque) void {
        C.SDL_SetTrayEntryCallback(self.to_c_ptr(), @ptrCast(callback), userdata);
    }
    pub fn click(self: *TrayEntry) void {
        C.SDL_ClickTrayEntry(self.to_c_ptr());
    }
    pub fn get_parent(self: *TrayEntry) ?*TrayMenu {
        return @ptrCast(C.SDL_GetTrayEntryParent(self.to_c_ptr()));
    }
};

pub const TrayCallback = fn (userdata: ?*anyopaque, entry: ?*TrayEntry) callconv(.c) void;

pub const TrayEntryFlags = Root.Flags.SimpleFlags(u32, enum(u32) {
    BUTTON = C.SDL_TRAYENTRY_BUTTON,
    CHECKBOX = C.SDL_TRAYENTRY_CHECKBOX,
    SUBMENU = C.SDL_TRAYENTRY_SUBMENU,
    DISABLED = C.SDL_TRAYENTRY_DISABLED,
    CHECKED = C.SDL_TRAYENTRY_CHECKED,
    _,
});

test "SDL3 -> wrapper APIs compile" {
    _ = &IoStream.current_offset;
    _ = &IoStream.read_from_stream_into_ptr;
    _ = &IoStream.write_from_ptr_into_stream;
    _ = &AsyncIo.get_size;
    _ = &Filesystem.get_user_folder;
    _ = &Thread.create_thread_with_begin_end;
    _ = &Thread.create_thread_with_props_begin_end;
    _ = &Thread.get_thread_id;
    _ = &Renderer.create_renderer_with_properties;
    _ = &Renderer.draw_many_rect_outlines;
    _ = &Renderer.draw_many_rects_filled;
    _ = &Renderer.draw_texture_rect_rotated;
    _ = &Renderer.draw_texture_rect_affine;
    _ = &Renderer.draw_texture_rect_nine_patch;
    _ = &Renderer.draw_vertices_as_triangles_raw;
    _ = &Renderer.draw_indexed_vertices_as_triangles_raw;
    _ = &Surface.create_surface_from;
    _ = &Surface.get_colorspace;
    _ = &Surface.set_color_palette;
    _ = &Surface.is_RLE_set;
    _ = &Surface.has_color_key;
    _ = &Surface.get_alpha_mod;
    _ = &Surface.set_clip_rect;
    _ = &Surface.get_clip_rect;
    _ = &Surface.convert_to_format_and_colorspace;
    _ = &Surface.blit_scaled_to;
    _ = &Surface.blit_scaled_unchecked_to;
    _ = &Texture.get_properties;
    _ = &Texture.get_renderer;
    _ = &Texture.lock_for_byte_write;
    _ = &Texture.lock_rect_for_byte_write;
    _ = &TextureWriteBytes.unlock;
    _ = &TextureWriteSurface.unlock;
    _ = &AudioDeviceID.get_channel_map;
    _ = &AudioStream.take_out_audio_data;
    _ = &Storage.open_app_readonly_storage_folder;
    _ = &Storage.rename_file_or_directory;
    _ = &Storage.copy_file;
    _ = &Storage.get_path_info;
    _ = &Storage.get_remaining_storage_space;
    _ = &Storage.get_directory_glob;
    _ = &Gamepad.get_id;
    _ = &Gamepad.get_touchpad_finger_state;
    _ = &Gamepad.get_joystick_api;
    _ = &Gamepad.get_bindings;
    _ = &Colorspace.get_chroma;
    _ = &LogicalPresentationMode.to_c;
    _ = &LogicalPresentationMode.from_c;
    _ = &PixelFormat.get_pixel_type;
    _ = &HapticCustom.to_c;
    _ = &HapticCustom.from_c;
    _ = &DisplayMode.to_c;
    _ = &DisplayMode.from_c;
    _ = &Window.get_fullscreen_display_mode;
    _ = &Window.get_icc_profile;
    _ = &Window.get_pixel_format;
    _ = &Window.create_popup_window;
    _ = &Window.get_flags;
    _ = &Window.get_aspect_ratio;
    _ = &DisplayID.get_all_fullscreen_modes;
    _ = &DisplayID.get_closest_fullscreen_mode;
    _ = &Window.get_all_windows;
    _ = &App.run_app;
    _ = &App.run_app_with_callbacks;
    _ = &App.set_assertion_handler;
    _ = &App.get_default_assertion_handler;
    _ = &App.get_assertion_handler_and_userdata;
    _ = &GpuDevice.window_supports_present_mode;
    _ = &GpuDevice.texture_supports_sample_count;
    _ = &GpuCommandBuffer.aquire_swapchain_texture;
    _ = &GpuCommandBuffer.wait_and_aquire_swapchain_texture;
    _ = &GpuRenderPass.set_viewport;
    _ = &GpuShaderFormatFlags.from_raw;
    _ = &HapticFeatures.from_raw;
    _ = &GlAttrProfileFlags.from_raw;
    _ = &GlAttrContextFlags.from_raw;
    _ = &GlAttrReleaseFlags.from_raw;
    _ = &GlAttrResetFlags.from_raw;
    _ = &MessageBoxFlags.from_raw;
    _ = &MessageBoxButtonFlags.from_raw;
    _ = &TrayEntryFlags.from_raw;
    _ = @sizeOf(WindowList);
    _ = @sizeOf(*const TimerCallback_NS);
    _ = &IoFile.save_and_free;
    _ = &IoFile.from_buffer;
    _ = &IoFile.free;
    _ = &Surface.scale_copy;
    _ = &Texture.get_size;
    _ = &PixelFormat.custom;
    _ = &PixelFormat.custom_four_cc;
    _ = &PixelFormat.get_flags;
    _ = &PixelFormat.get_pixel_type;
    _ = &PixelFormat.get_pixel_order;
    _ = &PixelFormat.get_pixel_layout;
    _ = &PixelFormat.bits_per_pixel;
    _ = &PixelFormat.bytes_per_pixel;
    _ = &PixelFormat.is_indexed;
    _ = &PixelFormat.is_packed;
    _ = &PixelFormat.is_array;
    _ = &PixelFormat.is_10_bit;
    _ = &PixelFormat.is_float;
    _ = &PixelFormat.is_integer;
    _ = &PixelFormat.has_alpha;
    _ = &PixelFormat.is_four_cc;
    _ = &PixelFormat.PixelOrder.from_raw;
    _ = &PixelFormat.PixelOrder.to_c;
    _ = &PixelRect.rect;
    _ = &PixelRect.rect_with_colorspace;
    _ = &PixelRect.rect_with_colorspace_and_props;
    _ = &PixelRect.convert_pixels;
    _ = &PixelRect.convert_pixels_and_colorspace;
    _ = &PixelRect.premultiply_alpha;
    _ = &ColorPalette.colors;
    _ = &AudioDeviceID.open_new_audio_stream;
    _ = &AudioDeviceID.set_postmix_callback;
    _ = &GamepadButton.from_string;
    _ = &GamepadAxis.from_string;
    _ = &JoystickID.get_gamepad_product_version;
    _ = &GpuViewport.from_rect;
    _ = &GpuVertexElementFormat.size;
    _ = &GpuRenderPass.set_blend_constants;
    _ = &DirectoryGlob.get_string;
    _ = &DirectoryGlob.free;
    _ = &SurfaceList.free;
    _ = &DisplayModeList.free;
    _ = &DisplayList.free;
    _ = &AudioChannelMap.free;
    _ = &AudioDeviceIDList.free;
    _ = &GamepadBindingList.free;
    _ = &GamepadsList.free;
    _ = &PreferredLocaleList.free;
    _ = &Event.convert_coords_to_render_coords;
    _ = &MouseMotionEvent.convert_coords_to_render_coords;
    _ = &MouseButtonEvent.convert_coords_to_render_coords;
    _ = &MouseWheelEvent.convert_coords_to_render_coords;
    _ = &JoyBallEvent.convert_coords_to_render_coords;
    _ = &GamepadTouchpadEvent.convert_coords_to_render_coords;
    _ = &TouchFingerEvent.convert_coords_to_render_coords;
    _ = &PenMotionEvent.convert_coords_to_render_coords;
    _ = &PenTouchEvent.convert_coords_to_render_coords;
    _ = &PenButtonEvent.convert_coords_to_render_coords;
    _ = &PenAxisEvent.convert_coords_to_render_coords;
    _ = &DropEvent.convert_coords_to_render_coords;
    _ = &Surface.remove_all_alternate_surfaces;
    _ = &Surface.unlock;
    _ = &Surface.fill_rect;
    _ = &Surface.fill_many_rects;
    _ = &Renderer.set_logical_presentation;
    _ = &App.quit_subsystems;
    _ = &HidDeviceChangeTracker.check_for_changes;
    _ = &HidDeviceChangeTracker.start_new_frame_and_check_for_changes;
}

test "SDL3 -> fixed wrapper logic" {
    // VERIFY: endian-specific F32 formats were swapped.
    try std.testing.expectEqual(@as(C.SDL_AudioFormat, C.SDL_AUDIO_F32LE), AudioFormat.F32_LE.to_c());
    try std.testing.expectEqual(@as(C.SDL_AudioFormat, C.SDL_AUDIO_F32BE), AudioFormat.F32_BE.to_c());

    // VERIFY: the J scancode was missing entirely.
    try std.testing.expectEqual(@as(C.SDL_Scancode, C.SDL_SCANCODE_J), Scancode.J.to_c());

    // VERIFY: AxisPosition clamping had reversed bounds.
    try std.testing.expectEqual(@as(f32, 1.0), (AxisPosition{ .val = 32767 }).to_percent());
    try std.testing.expectEqual(@as(f32, -1.0), (AxisPosition{ .val = -32768 }).to_percent());
    try std.testing.expectEqual(@as(i16, 32767), AxisPosition.from_percent(2.0).val);
    try std.testing.expectEqual(@as(i16, -32767), AxisPosition.from_percent(-2.0).val);

    // VERIFY: DisplayMode.data must be pointer-sized to keep the C ABI layout.
    try std.testing.expectEqual(@sizeOf(C.SDL_DisplayMode), @sizeOf(DisplayMode));
    try std.testing.expectEqual(@alignOf(C.SDL_DisplayMode), @alignOf(DisplayMode));
    try std.testing.expectEqual(@offsetOf(C.SDL_DisplayMode, "internal"), @offsetOf(DisplayMode, "data"));

    // VERIFY: SensorEvent.which is SDL_SensorID (Uint32), not a bool.
    try std.testing.expectEqual(@sizeOf(C.SDL_SensorEvent), @sizeOf(SensorEvent));
    try std.testing.expectEqual(@alignOf(C.SDL_SensorEvent), @alignOf(SensorEvent));
    try std.testing.expectEqual(@offsetOf(C.SDL_SensorEvent, "which"), @offsetOf(SensorEvent, "sensor_id"));
}

test "SDL3 -> color wrapper layouts match the C structs" {
    const rgba = Color.new(.{ .R = 1, .G = 2, .B = 3, .A = 4 });
    const c_rgba: C.SDL_Color = @as(*const C.SDL_Color, @ptrCast(@alignCast(&rgba))).*;
    try std.testing.expectEqual(@as(u8, 1), c_rgba.r);
    try std.testing.expectEqual(@as(u8, 2), c_rgba.g);
    try std.testing.expectEqual(@as(u8, 3), c_rgba.b);
    try std.testing.expectEqual(@as(u8, 4), c_rgba.a);
    try std.testing.expectEqual(@sizeOf(C.SDL_Color), @sizeOf(Color));
    try std.testing.expectEqual(@alignOf(C.SDL_Color), @alignOf(Color));

    const rgba_f = FColor.new(.{ .R = 1, .G = 2, .B = 3, .A = 4 });
    const c_rgba_f: C.SDL_FColor = @as(*const C.SDL_FColor, @ptrCast(@alignCast(&rgba_f))).*;
    try std.testing.expectEqual(@as(f32, 1), c_rgba_f.r);
    try std.testing.expectEqual(@as(f32, 2), c_rgba_f.g);
    try std.testing.expectEqual(@as(f32, 3), c_rgba_f.b);
    try std.testing.expectEqual(@as(f32, 4), c_rgba_f.a);
    try std.testing.expectEqual(@sizeOf(C.SDL_FColor), @sizeOf(FColor));
    try std.testing.expectEqual(@alignOf(C.SDL_FColor), @alignOf(FColor));

    const rgb = ColorRGB.new(.{ .R = 1, .G = 2, .B = 3 });
    const c_rgb: C.SDL_MessageBoxColor = @as(*const C.SDL_MessageBoxColor, @ptrCast(@alignCast(&rgb))).*;
    try std.testing.expectEqual(@as(u8, 1), c_rgb.r);
    try std.testing.expectEqual(@as(u8, 2), c_rgb.g);
    try std.testing.expectEqual(@as(u8, 3), c_rgb.b);
    try std.testing.expectEqual(@sizeOf(C.SDL_MessageBoxColor), @sizeOf(ColorRGB));
    try std.testing.expectEqual(@alignOf(C.SDL_MessageBoxColor), @alignOf(ColorRGB));

    try std.testing.expectEqual(@sizeOf(C.SDL_Vertex), @sizeOf(Vertex));
    try std.testing.expectEqual(@alignOf(C.SDL_Vertex), @alignOf(Vertex));
    try std.testing.expectEqual(@sizeOf(C.SDL_MessageBoxColorScheme), @sizeOf(MessageBoxColorScheme));
    try std.testing.expectEqual(@alignOf(C.SDL_MessageBoxColorScheme), @alignOf(MessageBoxColorScheme));
    try std.testing.expectEqual(@sizeOf(C.SDL_GPUColorTargetInfo), @sizeOf(GpuColorTargetInfo));
    try std.testing.expectEqual(@alignOf(C.SDL_GPUColorTargetInfo), @alignOf(GpuColorTargetInfo));
    try std.testing.expectEqual(@sizeOf(C.SDL_GPUBlitInfo), @sizeOf(GpuBlitInfo));
    try std.testing.expectEqual(@alignOf(C.SDL_GPUBlitInfo), @alignOf(GpuBlitInfo));
}

test "SDL3_new -> expanded API compiles" {
    _ = &Version.from_packed;
    _ = &Version.to_packed;
    _ = &Version.at_least;
    _ = &System.is_screen_saver_enabled;
    _ = &System.enable_screen_saver;
    _ = &System.disable_screen_saver;
    _ = &System.get_theme;
    _ = &System.get_num_logical_cpu_cores;
    _ = &System.get_cpu_cache_line_size;
    _ = &System.get_system_ram_megabytes;
    _ = &System.get_simd_alignment;
    _ = &System.get_cpu_features;
    _ = &System.get_version;
    _ = &System.get_revision;
    _ = &System.get_platform;
    _ = &System.open_url;
    _ = &System.is_tablet;
    _ = &System.is_tv;
    _ = &System.on_application_will_terminate;

    _ = &TlsId.get;
    _ = &TlsId.set;
    _ = &TlsId.cleanup;
    _ = &RwLock.create;
    _ = &RwLock.lock_shared;
    _ = &RwLock.lock_exclusive;
    _ = &RwLock.try_lock_shared;
    _ = &RwLock.try_lock_exclusive;
    _ = &RwLock.unlock;
    _ = &RwLock.destroy;
    _ = &Semaphore.create;
    _ = &Semaphore.destroy;
    _ = &Semaphore.wait;
    _ = &Semaphore.try_wait;
    _ = &Semaphore.wait_timeout;
    _ = &Semaphore.signal;
    _ = &Semaphore.get_value;
    _ = &Condition.create;
    _ = &Condition.destroy;
    _ = &Condition.signal;
    _ = &Condition.broadcast;
    _ = &Condition.wait;
    _ = &Condition.wait_timeout;

    _ = &Clipboard.get_primary_selection_text;
    _ = &Clipboard.set_primary_selection_text;
    _ = &Clipboard.has_primary_selection_text;
    _ = &Clipboard.set_data;
    _ = &Clipboard.clear_data;
    _ = &Clipboard.get_data;
    _ = &Clipboard.has_data;
    _ = &Clipboard.get_mime_types;
    _ = &OwnedBytes.slice;
    _ = &OwnedBytes.free;
    _ = &MimeTypeList.slice;
    _ = &MimeTypeList.free;

    _ = &Filesystem.get_current_directory;
    _ = &Filesystem.create_directory;
    _ = &Filesystem.enumerate_directory;
    _ = &Filesystem.remove_path;
    _ = &Filesystem.rename_path;
    _ = &Filesystem.copy_file;
    _ = &Filesystem.get_path_info;
    _ = &Filesystem.glob_directory;

    _ = &Keyboard.is_connected;
    _ = &Keyboard.get_all;
    _ = &Keyboard.get_focus;
    _ = &Keyboard.get_state;
    _ = &Keyboard.reset;
    _ = &Keyboard.get_mod_state;
    _ = &Keyboard.set_mod_state;
    _ = &Keyboard.get_scancode_from_name;
    _ = &Keyboard.get_keycode_from_name;
    _ = &Keyboard.get_scancode_from_key;
    _ = &Keyboard.get_key_from_scancode;
    _ = &Keyboard.get_scancode_name;
    _ = &Keyboard.get_key_name;
    _ = &Keyboard.set_scancode_name;
    _ = &Keyboard.has_screen_keyboard_support;

    _ = &Mouse.is_connected;
    _ = &Mouse.get_all;
    _ = &Mouse.get_focus;
    _ = &Mouse.get_state;
    _ = &Mouse.get_global_state;
    _ = &Mouse.get_relative_state;
    _ = &Mouse.warp_global;
    _ = &Mouse.capture;

    _ = &Cursor.create;
    _ = &Cursor.create_color;
    _ = &Cursor.create_system;
    _ = &Cursor.set;
    _ = &Cursor.get_current;
    _ = &Cursor.get_default;
    _ = &Cursor.destroy;
    _ = &Cursor.show;
    _ = &Cursor.hide;
    _ = &Cursor.is_visible;

    _ = &Event.pump;
    _ = &Event.poll;
    _ = &Event.wait;
    _ = &Event.wait_timeout;
    _ = &Event.push;
    _ = &Event.peep;
    _ = &Event.has;
    _ = &Event.has_range;
    _ = &Event.flush;
    _ = &Event.flush_range;
    _ = &Event.set_filter;
    _ = &Event.get_filter;
    _ = &Event.add_watch;
    _ = &Event.remove_watch;
    _ = &Event.filter_existing;
    _ = &Event.set_enabled;
    _ = &Event.is_enabled;
    _ = &Event.register_custom;
    _ = &Event.get_window;
    _ = &Event.describe;

    _ = &Camera.get_permission_state;
    _ = &Camera.get_id;
    _ = &Camera.get_properties;
    _ = &Camera.get_format;
    _ = &Camera.acquire_frame;
    _ = &Camera.release_frame;
    _ = &Camera.close;
    _ = &CameraSpecList.slice;
    _ = &CameraSpecList.free;
    _ = &CameraID.get_driver_count;
    _ = &CameraID.get_driver_name;
    _ = &CameraID.get_current_driver_name;
    _ = &CameraID.get_all;
    _ = &CameraID.get_supported_formats;
    _ = &CameraID.get_name;
    _ = &CameraID.get_position;
    _ = &CameraID.open;

    _ = &Scancode.to_key;
    _ = &Scancode.set_name;
    _ = &Scancode.name;
    _ = &Keycode.to_scancode;
    _ = &Keycode.name;

    _ = &SharedObject.load;
    _ = &SharedObject.load_function;
    _ = &SharedObject.unload;
    _ = &Logging.set_all_priorities;
    _ = &Logging.set_priority;
    _ = &Logging.get_priority;
    _ = &Logging.reset_priorities;
    _ = &Logging.set_priority_prefix;
    _ = &Logging.get_default_output_function;
    _ = &Logging.get_output_function;
    _ = &Logging.set_output_function;

    _ = &MessageBoxData.show;
    _ = &MessageBoxData.show_simple;
    _ = &MetalView.create;
    _ = &MetalView.destroy;
    _ = &MetalView.get_layer;

    _ = &Process.create;
    _ = &Process.create_with_properties;
    _ = &Process.get_properties;
    _ = &Process.read;
    _ = &Process.get_input;
    _ = &Process.get_output;
    _ = &Process.kill;
    _ = &Process.wait;
    _ = &Process.destroy;

    _ = &DateTime.to_time;
    _ = &Time.get_date_time_locale_preferences;
    _ = &Time.get_current_ns;
    _ = &Time.to_date_time;
    _ = &Time.to_windows_ticks;
    _ = &Time.from_windows_ticks;
    _ = &Time.get_days_in_month;
    _ = &Time.get_day_of_year;
    _ = &Time.get_day_of_week;
    _ = &Time.add_timer;
    _ = &Time.add_timer_ns;
    _ = &Time.remove_timer;

    _ = &Tray.update_all;
    _ = &Tray.create;
    _ = &Tray.set_icon;
    _ = &Tray.set_tooltip;
    _ = &Tray.create_menu;
    _ = &Tray.get_menu;
    _ = &Tray.destroy;
    _ = &TrayMenu.get_entries;
    _ = &TrayMenu.insert_entry;
    _ = &TrayMenu.get_parent_entry;
    _ = &TrayMenu.get_parent_tray;
    _ = &TrayEntry.create_submenu;
    _ = &TrayEntry.get_submenu;
    _ = &TrayEntry.remove;
    _ = &TrayEntry.set_label;
    _ = &TrayEntry.get_label;
    _ = &TrayEntry.set_checked;
    _ = &TrayEntry.is_checked;
    _ = &TrayEntry.set_enabled;
    _ = &TrayEntry.is_enabled;
    _ = &TrayEntry.set_callback;
    _ = &TrayEntry.click;
    _ = &TrayEntry.get_parent;

    _ = &Window.start_text_input;
    _ = &Window.start_text_input_with_properties;
    _ = &Window.is_text_input_active;
    _ = &Window.stop_text_input;
    _ = &Window.clear_composition;
    _ = &Window.set_text_input_area;
    _ = &Window.get_text_input_area;
    _ = &Window.is_screen_keyboard_shown;
    _ = &Window.show_simple_message_box;
    _ = &Window.create_gl_context;
    _ = &Window.make_gl_context_current;
    _ = &Window.swap_gl_window;
    _ = &Window.create_metal_view;
    _ = &OpenGL.load_library;
    _ = &OpenGL.get_proc_address;
    _ = &OpenGL.unload_library;
    _ = &OpenGL.is_extension_supported;
    _ = &OpenGL.reset_attributes;
    _ = &OpenGL.set_attribute;
    _ = &OpenGL.get_attribute;
    _ = &OpenGL.get_current_window;
    _ = &OpenGL.get_current_context;
    _ = &OpenGL.set_swap_interval;
    _ = &OpenGL.get_swap_interval;
    _ = &GlContext.get_current;
    _ = &GlContext.destroy;
    _ = &PixelFormat.name;
    _ = &PixelFormat.get_masks;
    _ = &PixelFormat.from_masks;
    _ = &PixelFormat.details;
    _ = &PixelFormatDetails.map_rgb;
    _ = &PixelFormatDetails.map_rgba;
    _ = &PixelFormatDetails.get_rgb;
    _ = &PixelFormatDetails.get_rgba;
    _ = &ColorPalette.create;
    _ = &ColorPalette.set_colors;
    _ = &ColorPalette.destroy;
    _ = &KeyboardID.get_name;
    _ = &MouseID.get_name;
    _ = &PowerState.get_info;
    _ = &Sandbox.get;
    _ = &Locale.get_preferred;
    _ = &Sensor.get_properties;
    _ = &Sensor.get_name;
    _ = &Sensor.get_type;
    _ = &Sensor.get_non_portable_type;
    _ = &Sensor.get_id;
    _ = &Sensor.get_data;
    _ = &Sensor.close;
    _ = &Sensor.update_all;
    _ = &SensorID.get_all;
    _ = &SensorID.get_name;
    _ = &SensorID.get_type;
    _ = &SensorID.get_non_portable_type;
    _ = &SensorID.open;
    _ = &SensorID.get_existing;
    _ = &X11.set_event_hook;
}

fn expectLayout(comptime ZigType: type, comptime CType: type) !void {
    try std.testing.expectEqual(@sizeOf(CType), @sizeOf(ZigType));
    try std.testing.expectEqual(@alignOf(CType), @alignOf(ZigType));
}

test "SDL3_new -> ABI layout matches translated C" {
    try expectLayout(Rect, C.SDL_Rect);
    try expectLayout(RectU32, C.SDL_Rect);
    try expectLayout(RectF, C.SDL_FRect);
    try expectLayout(Vec2i, C.SDL_Point);
    try expectLayout(Vec2f, C.SDL_FPoint);
    try expectLayout(Color, C.SDL_Color);
    try expectLayout(FColor, C.SDL_FColor);
    try expectLayout(ColorRGB, C.SDL_MessageBoxColor);
    try expectLayout(Vertex, C.SDL_Vertex);
    try expectLayout(Surface, C.SDL_Surface);
    try expectLayout(DisplayMode, C.SDL_DisplayMode);
    try expectLayout(AudioSpec, C.SDL_AudioSpec);
    try expectLayout(PixelFormatDetails, C.SDL_PixelFormatDetails);
    try expectLayout(CameraSpec, C.SDL_CameraSpec);
    try expectLayout(Guid, C.SDL_GUID);
    try expectLayout(Event, C.SDL_Event);
    try expectLayout(CommonEvent, C.SDL_CommonEvent);
    try expectLayout(KeyboardEvent, C.SDL_KeyboardEvent);
    try expectLayout(MouseMotionEvent, C.SDL_MouseMotionEvent);
    try expectLayout(PinchFingerEvent, C.SDL_PinchFingerEvent);
    try expectLayout(CursorFrameInfo, C.SDL_CursorFrameInfo);
    try expectLayout(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo);
    try expectLayout(GpuVulkanOptions, C.SDL_GPUVulkanOptions);
    try expectLayout(MessageBoxData, C.SDL_MessageBoxData);
    try expectLayout(MessageBoxColorScheme, C.SDL_MessageBoxColorScheme);
    try expectLayout(DateTime, C.SDL_DateTime);
    try expectLayout(PathInfo, C.SDL_PathInfo);
    try expectLayout(GpuColorTargetInfo, C.SDL_GPUColorTargetInfo);
    try expectLayout(GpuBlitInfo, C.SDL_GPUBlitInfo);

    try std.testing.expectEqual(@offsetOf(C.SDL_DisplayMode, "internal"), @offsetOf(DisplayMode, "data"));
    try std.testing.expectEqual(@offsetOf(C.SDL_MessageBoxData, "window"), @offsetOf(MessageBoxData, "window"));
}

// -----------------------------------------------------------------------------
// SDL_stdinc completeness layer
// -----------------------------------------------------------------------------
// SDL exposes a portable subset of the C standard library. These wrappers keep
// the same operations available without leaking the `SDL_` prefix into Zig
// code, and prefer slices/optionals where the C API permits them.

pub const CompareCallback = fn (a: ?*const anyopaque, b: ?*const anyopaque) callconv(.c) c_int;
pub const CompareCallbackContext = fn (userdata: ?*anyopaque, a: ?*const anyopaque, b: ?*const anyopaque) callconv(.c) c_int;

pub const OwnedWideString = struct {
    ptr: [*]C.wchar_t,
    len: usize,

    pub fn slice(self: OwnedWideString) []C.wchar_t {
        return self.ptr[0..self.len];
    }
    pub fn free(self: OwnedWideString) void {
        Mem.free(@ptrCast(self.ptr));
    }
};

pub const Std = struct {
    pub fn qsort(base: []u8, element_size: usize, compare: *const CompareCallback) void {
        C.SDL_qsort(base.ptr, base.len / element_size, element_size, @ptrCast(compare));
    }
    pub fn bsearch(key: ?*const anyopaque, base: []const u8, element_size: usize, compare: *const CompareCallback) ?*anyopaque {
        return C.SDL_bsearch(key, base.ptr, base.len / element_size, element_size, @ptrCast(compare));
    }
    pub fn qsort_r(base: []u8, element_size: usize, compare: *const CompareCallbackContext, userdata: ?*anyopaque) void {
        C.SDL_qsort_r(base.ptr, base.len / element_size, element_size, @ptrCast(compare), userdata);
    }
    pub fn bsearch_r(key: ?*const anyopaque, base: []const u8, element_size: usize, compare: *const CompareCallbackContext, userdata: ?*anyopaque) ?*anyopaque {
        return C.SDL_bsearch_r(key, base.ptr, base.len / element_size, element_size, @ptrCast(compare), userdata);
    }

    pub fn abs(value: c_int) c_int {
        return C.SDL_abs(value);
    }
    pub fn is_alpha(value: u8) bool {
        return C.SDL_isalpha(value) != 0;
    }
    pub fn is_alnum(value: u8) bool {
        return C.SDL_isalnum(value) != 0;
    }
    pub fn is_blank(value: u8) bool {
        return C.SDL_isblank(value) != 0;
    }
    pub fn is_control(value: u8) bool {
        return C.SDL_iscntrl(value) != 0;
    }
    pub fn is_digit(value: u8) bool {
        return C.SDL_isdigit(value) != 0;
    }
    pub fn is_hex_digit(value: u8) bool {
        return C.SDL_isxdigit(value) != 0;
    }
    pub fn is_punctuation(value: u8) bool {
        return C.SDL_ispunct(value) != 0;
    }
    pub fn is_space(value: u8) bool {
        return C.SDL_isspace(value) != 0;
    }
    pub fn is_upper(value: u8) bool {
        return C.SDL_isupper(value) != 0;
    }
    pub fn is_lower(value: u8) bool {
        return C.SDL_islower(value) != 0;
    }
    pub fn is_print(value: u8) bool {
        return C.SDL_isprint(value) != 0;
    }
    pub fn is_graph(value: u8) bool {
        return C.SDL_isgraph(value) != 0;
    }
    pub fn to_upper(value: u8) u8 {
        return @intCast(C.SDL_toupper(value));
    }
    pub fn to_lower(value: u8) u8 {
        return @intCast(C.SDL_tolower(value));
    }

    pub fn crc16(initial: u16, data: []const u8) u16 {
        return C.SDL_crc16(initial, data.ptr, data.len);
    }
    pub fn crc32(initial: u32, data: []const u8) u32 {
        return C.SDL_crc32(initial, data.ptr, data.len);
    }
    pub fn murmur3_32(data: []const u8, seed: u32) u32 {
        return C.SDL_murmur3_32(data.ptr, data.len, seed);
    }

    pub fn memcpy(dst: []u8, src: []const u8) void {
        assert(src.len <= dst.len);
        _ = C.SDL_memcpy(dst.ptr, src.ptr, src.len);
    }
    pub fn memmove(dst: []u8, src: []const u8) void {
        assert(src.len <= dst.len);
        _ = C.SDL_memmove(dst.ptr, src.ptr, src.len);
    }
    pub fn memset(dst: []u8, value: u8) void {
        _ = C.SDL_memset(dst.ptr, value, dst.len);
    }
    pub fn memset4(dst: []u32, value: u32) void {
        _ = C.SDL_memset4(dst.ptr, value, dst.len);
    }
    pub fn memcmp(a: []const u8, b: []const u8) c_int {
        return C.SDL_memcmp(a.ptr, b.ptr, @min(a.len, b.len));
    }

    pub fn wcslen(str: []const C.wchar_t) usize {
        return C.SDL_wcslen(str.ptr);
    }
    pub fn wcsnlen(str: []const C.wchar_t, maxlen: usize) usize {
        return C.SDL_wcsnlen(str.ptr, maxlen);
    }
    pub fn wcslcpy(dst: []C.wchar_t, src: []const C.wchar_t) usize {
        return C.SDL_wcslcpy(dst.ptr, src.ptr, dst.len);
    }
    pub fn wcslcat(dst: []C.wchar_t, src: []const C.wchar_t) usize {
        return C.SDL_wcslcat(dst.ptr, src.ptr, dst.len);
    }
    pub fn wcsdup(str: []const C.wchar_t) Error!OwnedWideString {
        const ptr = C.SDL_wcsdup(str.ptr);
        if (ptr == null) return Error.SDL_out_of_memory;
        return .{ .ptr = @ptrCast(ptr), .len = C.SDL_wcslen(ptr) };
    }
    pub fn wcsstr(haystack: []const C.wchar_t, needle: []const C.wchar_t) ?[*:0]C.wchar_t {
        return @ptrCast(C.SDL_wcsstr(haystack.ptr, needle.ptr));
    }
    pub fn wcsnstr(haystack: []const C.wchar_t, needle: []const C.wchar_t, maxlen: usize) ?[*:0]C.wchar_t {
        return @ptrCast(C.SDL_wcsnstr(haystack.ptr, needle.ptr, maxlen));
    }
    pub fn wcscmp(a: []const C.wchar_t, b: []const C.wchar_t) c_int {
        return C.SDL_wcscmp(a.ptr, b.ptr);
    }
    pub fn wcsncmp(a: []const C.wchar_t, b: []const C.wchar_t, maxlen: usize) c_int {
        return C.SDL_wcsncmp(a.ptr, b.ptr, maxlen);
    }
    pub fn wcscasecmp(a: []const C.wchar_t, b: []const C.wchar_t) c_int {
        return C.SDL_wcscasecmp(a.ptr, b.ptr);
    }
    pub fn wcsncasecmp(a: []const C.wchar_t, b: []const C.wchar_t, maxlen: usize) c_int {
        return C.SDL_wcsncasecmp(a.ptr, b.ptr, maxlen);
    }
    pub fn wcstol(str: []const C.wchar_t, base: c_int) c_long {
        return C.SDL_wcstol(str.ptr, null, base);
    }

    pub fn strlen(str: []const u8) usize {
        return str.len;
    }
    pub fn strnlen(str: [:0]const u8, maxlen: usize) usize {
        return C.SDL_strnlen(str.ptr, maxlen);
    }
    pub fn strlcpy(dst: []u8, src: []const u8) usize {
        return C.SDL_strlcpy(dst.ptr, src.ptr, dst.len);
    }
    pub fn utf8strlcpy(dst: []u8, src: []const u8) usize {
        return C.SDL_utf8strlcpy(dst.ptr, src.ptr, dst.len);
    }
    pub fn strlcat(dst: []u8, src: []const u8) usize {
        return C.SDL_strlcat(dst.ptr, src.ptr, dst.len);
    }
    pub fn strdup(str: [:0]const u8) Error!OwnedString {
        const ptr = C.SDL_strdup(str.ptr);
        if (ptr == null) return Error.SDL_out_of_memory;
        return .{ .str = @ptrCast(ptr) };
    }
    pub fn strndup(str: [:0]const u8, maxlen: usize) Error!OwnedString {
        const ptr = C.SDL_strndup(str.ptr, maxlen);
        if (ptr == null) return Error.SDL_out_of_memory;
        return .{ .str = @ptrCast(ptr) };
    }
    pub fn strrev(str: []u8) []u8 {
        _ = C.SDL_strrev(str.ptr);
        return str;
    }
    pub fn strupr(str: []u8) []u8 {
        _ = C.SDL_strupr(str.ptr);
        return str;
    }
    pub fn strlwr(str: []u8) []u8 {
        _ = C.SDL_strlwr(str.ptr);
        return str;
    }
    pub fn strchr(str: []const u8, value: u8) ?[*:0]u8 {
        return @ptrCast(C.SDL_strchr(str.ptr, value));
    }
    pub fn strrchr(str: []const u8, value: u8) ?[*:0]u8 {
        return @ptrCast(C.SDL_strrchr(str.ptr, value));
    }
    pub fn strstr(haystack: []const u8, needle: []const u8) ?[*:0]u8 {
        return @ptrCast(C.SDL_strstr(haystack.ptr, needle.ptr));
    }
    pub fn strnstr(haystack: []const u8, needle: []const u8, maxlen: usize) ?[*:0]u8 {
        return @ptrCast(C.SDL_strnstr(haystack.ptr, needle.ptr, maxlen));
    }
    pub fn strcasestr(haystack: []const u8, needle: []const u8) ?[*:0]u8 {
        return @ptrCast(C.SDL_strcasestr(haystack.ptr, needle.ptr));
    }
    pub fn strtok_r(str: ?[:0]u8, delim: []const u8, saveptr: *?[*:0]u8) ?[*:0]u8 {
        const str_ptr: ?[*:0]u8 = if (str) |s| s.ptr else null;
        return @ptrCast(C.SDL_strtok_r(str_ptr, delim.ptr, @ptrCast(saveptr)));
    }
    pub fn utf8strlen(str: []const u8) usize {
        return C.SDL_utf8strlen(str.ptr);
    }
    pub fn utf8strnlen(str: []const u8, max_bytes: usize) usize {
        return C.SDL_utf8strnlen(str.ptr, max_bytes);
    }

    fn copy_number_into(ptr: [*c]u8, buffer: []u8) ?[]u8 {
        if (ptr == null) return null;
        const cstr: [*:0]const u8 = @ptrCast(ptr);
        return buffer[0..std.mem.len(cstr)];
    }
    pub fn itoa(value: c_int, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_itoa(value, buffer.ptr, radix), buffer);
    }
    pub fn uitoa(value: c_uint, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_uitoa(value, buffer.ptr, radix), buffer);
    }
    pub fn ltoa(value: c_long, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_ltoa(value, buffer.ptr, radix), buffer);
    }
    pub fn ultoa(value: c_ulong, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_ultoa(value, buffer.ptr, radix), buffer);
    }
    pub fn lltoa(value: c_longlong, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_lltoa(value, buffer.ptr, radix), buffer);
    }
    pub fn ulltoa(value: c_ulonglong, buffer: []u8, radix: c_int) ?[]u8 {
        return copy_number_into(C.SDL_ulltoa(value, buffer.ptr, radix), buffer);
    }
    pub fn atoi(str: [:0]const u8) c_int {
        return C.SDL_atoi(str.ptr);
    }
    pub fn atof(str: [:0]const u8) f64 {
        return C.SDL_atof(str.ptr);
    }
    pub fn strtol(str: [:0]const u8, base: c_int) c_long {
        return C.SDL_strtol(str.ptr, null, base);
    }
    pub fn strtoul(str: [:0]const u8, base: c_int) c_ulong {
        return C.SDL_strtoul(str.ptr, null, base);
    }
    pub fn strtoll(str: [:0]const u8, base: c_int) c_longlong {
        return C.SDL_strtoll(str.ptr, null, base);
    }
    pub fn strtoull(str: [:0]const u8, base: c_int) c_ulonglong {
        return C.SDL_strtoull(str.ptr, null, base);
    }
    pub fn strtod(str: [:0]const u8) f64 {
        return C.SDL_strtod(str.ptr, null);
    }
    pub fn strcmp(a: []const u8, b: []const u8) c_int {
        return C.SDL_strcmp(a.ptr, b.ptr);
    }
    pub fn strncmp(a: []const u8, b: []const u8, maxlen: usize) c_int {
        return C.SDL_strncmp(a.ptr, b.ptr, maxlen);
    }
    pub fn strcasecmp(a: []const u8, b: []const u8) c_int {
        return C.SDL_strcasecmp(a.ptr, b.ptr);
    }
    pub fn strncasecmp(a: []const u8, b: []const u8, maxlen: usize) c_int {
        return C.SDL_strncasecmp(a.ptr, b.ptr, maxlen);
    }
    pub fn strpbrk(str: []const u8, breakset: []const u8) ?[*:0]u8 {
        return @ptrCast(C.SDL_strpbrk(str.ptr, breakset.ptr));
    }

    pub fn step_utf8(str: *?[*:0]const u8, remaining: *usize) u32 {
        return C.SDL_StepUTF8(@ptrCast(str), remaining);
    }
    pub fn step_back_utf8(start: [*:0]const u8, str: *?[*:0]const u8) u32 {
        return C.SDL_StepBackUTF8(start, @ptrCast(str));
    }
    pub fn codepoint_to_utf8(codepoint: u32, dst: []u8) Error![]u8 {
        if (dst.len == 0) return Error.SDL_invalid_value;
        const end = C.SDL_UCS4ToUTF8(codepoint, dst.ptr);
        if (end == null) return Error.SDL_invalid_value;
        const written = @intFromPtr(end) - @intFromPtr(dst.ptr);
        return dst[0..written];
    }

    pub fn sscanf(text: [:0]const u8, comptime fmt: [:0]const u8, args: anytype) c_int {
        return @call(.auto, C.SDL_sscanf, .{ text.ptr, fmt.ptr } ++ args);
    }
    pub fn vsscanf(text: [:0]const u8, fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) c_int {
        return C.SDL_vsscanf(text.ptr, fmt.ptr, @ptrCast(ap));
    }
    pub fn snprintf(buffer: []u8, comptime fmt: [:0]const u8, args: anytype) c_int {
        return @call(.auto, C.SDL_snprintf, .{ buffer.ptr, buffer.len, fmt.ptr } ++ args);
    }
    pub fn swprintf(buffer: []C.wchar_t, comptime fmt: [:0]const C.wchar_t, args: anytype) c_int {
        return @call(.auto, C.SDL_swprintf, .{ buffer.ptr, buffer.len, fmt.ptr } ++ args);
    }
    pub fn vsnprintf(buffer: []u8, fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) c_int {
        return C.SDL_vsnprintf(buffer.ptr, buffer.len, fmt.ptr, @ptrCast(ap));
    }
    pub fn vswprintf(buffer: []C.wchar_t, fmt: [:0]const C.wchar_t, ap: *C.struct___va_list_tag_1) c_int {
        return C.SDL_vswprintf(buffer.ptr, buffer.len, fmt.ptr, @ptrCast(ap));
    }
    pub fn asprintf(comptime fmt: [:0]const u8, args: anytype) Error!OwnedString {
        var result: [*c]u8 = null;
        const count = @call(.auto, C.SDL_asprintf, .{ &result, fmt.ptr } ++ args);
        if (count < 0 or result == null) return Error.SDL_operation_failure;
        return .{ .str = @ptrCast(result) };
    }
    pub fn vasprintf(comptime fmt: [:0]const u8, ap: *C.struct___va_list_tag_1) Error!OwnedString {
        var result: [*c]u8 = null;
        const count = C.SDL_vasprintf(&result, fmt.ptr, @ptrCast(ap));
        if (count < 0 or result == null) return Error.SDL_operation_failure;
        return .{ .str = @ptrCast(result) };
    }

    pub fn srand(seed: u64) void {
        C.SDL_srand(seed);
    }
    pub fn rand(max: i32) i32 {
        return C.SDL_rand(max);
    }
    pub fn randf() f32 {
        return C.SDL_randf();
    }
    pub fn rand_bits() u32 {
        return C.SDL_rand_bits();
    }
    pub fn rand_r(state: *u64, max: i32) i32 {
        return C.SDL_rand_r(@ptrCast(state), max);
    }
    pub fn randf_r(state: *u64) f32 {
        return C.SDL_randf_r(@ptrCast(state));
    }
    pub fn rand_bits_r(state: *u64) u32 {
        return C.SDL_rand_bits_r(@ptrCast(state));
    }

    pub const Iconv = struct {
        handle: C.SDL_iconv_t,

        pub fn open(to_code: [:0]const u8, from_code: [:0]const u8) Error!Iconv {
            const handle = C.SDL_iconv_open(to_code.ptr, from_code.ptr);
            if (handle == null) return Error.SDL_operation_failure;
            return .{ .handle = handle };
        }
        pub fn close(self: *Iconv) Error!void {
            return ok_or_fail_err(C.SDL_iconv_close(self.handle) == 0);
        }
        pub fn convert(self: *Iconv, in_buf: *[*c]const u8, in_left: *usize, out_buf: *[*c]u8, out_left: *usize) usize {
            return C.SDL_iconv(self.handle, in_buf, in_left, out_buf, out_left);
        }
        pub fn convert_string(to_code: [:0]const u8, from_code: [:0]const u8, input: []const u8) Error!OwnedBytes {
            const ptr = C.SDL_iconv_string(to_code.ptr, from_code.ptr, input.ptr, input.len);
            if (ptr == null) return Error.SDL_operation_failure;
            return .{ .ptr = @ptrCast(ptr), .len = C.SDL_strlen(ptr) };
        }
    };
};

pub const Math = struct {
    pub fn acos(x: f64) f64 {
        return C.SDL_acos(x);
    }
    pub fn acosf(x: f32) f32 {
        return C.SDL_acosf(x);
    }
    pub fn asin(x: f64) f64 {
        return C.SDL_asin(x);
    }
    pub fn asinf(x: f32) f32 {
        return C.SDL_asinf(x);
    }
    pub fn atan(x: f64) f64 {
        return C.SDL_atan(x);
    }
    pub fn atanf(x: f32) f32 {
        return C.SDL_atanf(x);
    }
    pub fn atan2(y: f64, x: f64) f64 {
        return C.SDL_atan2(y, x);
    }
    pub fn atan2f(y: f32, x: f32) f32 {
        return C.SDL_atan2f(y, x);
    }
    pub fn ceil(x: f64) f64 {
        return C.SDL_ceil(x);
    }
    pub fn ceilf(x: f32) f32 {
        return C.SDL_ceilf(x);
    }
    pub fn copysign(x: f64, y: f64) f64 {
        return C.SDL_copysign(x, y);
    }
    pub fn copysignf(x: f32, y: f32) f32 {
        return C.SDL_copysignf(x, y);
    }
    pub fn cos(x: f64) f64 {
        return C.SDL_cos(x);
    }
    pub fn cosf(x: f32) f32 {
        return C.SDL_cosf(x);
    }
    pub fn exp(x: f64) f64 {
        return C.SDL_exp(x);
    }
    pub fn expf(x: f32) f32 {
        return C.SDL_expf(x);
    }
    pub fn fabs(x: f64) f64 {
        return C.SDL_fabs(x);
    }
    pub fn fabsf(x: f32) f32 {
        return C.SDL_fabsf(x);
    }
    pub fn floor(x: f64) f64 {
        return C.SDL_floor(x);
    }
    pub fn floorf(x: f32) f32 {
        return C.SDL_floorf(x);
    }
    pub fn trunc(x: f64) f64 {
        return C.SDL_trunc(x);
    }
    pub fn truncf(x: f32) f32 {
        return C.SDL_truncf(x);
    }
    pub fn fmod(x: f64, y: f64) f64 {
        return C.SDL_fmod(x, y);
    }
    pub fn fmodf(x: f32, y: f32) f32 {
        return C.SDL_fmodf(x, y);
    }
    pub fn is_inf(x: f64) bool {
        return C.SDL_isinf(x) != 0;
    }
    pub fn is_inf_f32(x: f32) bool {
        return C.SDL_isinff(x) != 0;
    }
    pub fn is_nan(x: f64) bool {
        return C.SDL_isnan(x) != 0;
    }
    pub fn is_nan_f32(x: f32) bool {
        return C.SDL_isnanf(x) != 0;
    }
    pub fn log(x: f64) f64 {
        return C.SDL_log(x);
    }
    pub fn logf(x: f32) f32 {
        return C.SDL_logf(x);
    }
    pub fn log10(x: f64) f64 {
        return C.SDL_log10(x);
    }
    pub fn log10f(x: f32) f32 {
        return C.SDL_log10f(x);
    }
    pub fn modf(x: f64, integral_part: *f64) f64 {
        return C.SDL_modf(x, integral_part);
    }
    pub fn modff(x: f32, integral_part: *f32) f32 {
        return C.SDL_modff(x, integral_part);
    }
    pub fn pow(x: f64, y: f64) f64 {
        return C.SDL_pow(x, y);
    }
    pub fn powf(x: f32, y: f32) f32 {
        return C.SDL_powf(x, y);
    }
    pub fn round(x: f64) f64 {
        return C.SDL_round(x);
    }
    pub fn roundf(x: f32) f32 {
        return C.SDL_roundf(x);
    }
    pub fn lround(x: f64) c_long {
        return C.SDL_lround(x);
    }
    pub fn lroundf(x: f32) c_long {
        return C.SDL_lroundf(x);
    }
    pub fn scalbn(x: f64, exponent: c_int) f64 {
        return C.SDL_scalbn(x, exponent);
    }
    pub fn scalbnf(x: f32, exponent: c_int) f32 {
        return C.SDL_scalbnf(x, exponent);
    }
    pub fn sin(x: f64) f64 {
        return C.SDL_sin(x);
    }
    pub fn sinf(x: f32) f32 {
        return C.SDL_sinf(x);
    }
    pub fn sqrt(x: f64) f64 {
        return C.SDL_sqrt(x);
    }
    pub fn sqrtf(x: f32) f32 {
        return C.SDL_sqrtf(x);
    }
    pub fn tan(x: f64) f64 {
        return C.SDL_tan(x);
    }
    pub fn tanf(x: f32) f32 {
        return C.SDL_tanf(x);
    }
};

// -----------------------------------------------------------------------------
// Additional public types used by the completion layer
// -----------------------------------------------------------------------------

pub const HapticEffectID = c_int;
pub const HapticEffectType = u16;
pub const GamepadButtonLabel = GamepadFaceButtonLabel;

pub const GpuVulkanOptions = extern struct {
    vulkan_api_version: u32 = 0,
    feature_list: ?*anyopaque = null,
    vulkan_10_physical_device_features: ?*anyopaque = null,
    device_extension_count: u32 = 0,
    device_extension_names: ?[*]const [*:0]const u8 = null,
    instance_extension_count: u32 = 0,
    instance_extension_names: ?[*]const [*:0]const u8 = null,

    pub const to_c_ptr = c_non_opaque_conversions(GpuVulkanOptions, C.SDL_GPUVulkanOptions).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuVulkanOptions, C.SDL_GPUVulkanOptions).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(GpuVulkanOptions, C.SDL_GPUVulkanOptions).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuVulkanOptions, C.SDL_GPUVulkanOptions).to_c;
    pub const from_c = c_non_opaque_conversions(GpuVulkanOptions, C.SDL_GPUVulkanOptions).from_c;
};

pub const JoystickConnectionState = ControllerConnectionState;

pub const TextureAddressMode = enum(c_int) {
    INVALID = C.SDL_TEXTURE_ADDRESS_INVALID,
    AUTO = C.SDL_TEXTURE_ADDRESS_AUTO,
    CLAMP = C.SDL_TEXTURE_ADDRESS_CLAMP,
    WRAP = C.SDL_TEXTURE_ADDRESS_WRAP,

    pub const to_c = c_enum_conversions(TextureAddressMode, C.SDL_TextureAddressMode).to_c;
    pub const from_c = c_enum_conversions(TextureAddressMode, C.SDL_TextureAddressMode).from_c;
};

pub const ProgressState = enum(c_int) {
    INVALID = C.SDL_PROGRESS_STATE_INVALID,
    NONE = C.SDL_PROGRESS_STATE_NONE,
    INDETERMINATE = C.SDL_PROGRESS_STATE_INDETERMINATE,
    NORMAL = C.SDL_PROGRESS_STATE_NORMAL,
    PAUSED = C.SDL_PROGRESS_STATE_PAUSED,
    ERROR = C.SDL_PROGRESS_STATE_ERROR,

    pub const to_c = c_enum_conversions(ProgressState, C.SDL_ProgressState).to_c;
    pub const from_c = c_enum_conversions(ProgressState, C.SDL_ProgressState).from_c;
};

pub const PenDeviceType = enum(c_int) {
    INVALID = C.SDL_PEN_DEVICE_TYPE_INVALID,
    UNKNOWN = C.SDL_PEN_DEVICE_TYPE_UNKNOWN,
    DIRECT = C.SDL_PEN_DEVICE_TYPE_DIRECT,
    INDIRECT = C.SDL_PEN_DEVICE_TYPE_INDIRECT,

    pub const to_c = c_enum_conversions(PenDeviceType, C.SDL_PenDeviceType).to_c;
    pub const from_c = c_enum_conversions(PenDeviceType, C.SDL_PenDeviceType).from_c;
};

pub const MouseMotionTransformCallback = fn (
    userdata: ?*anyopaque,
    timestamp: u64,
    window: ?*Window,
    mouse_id: MouseID,
    x: *f32,
    y: *f32,
) callconv(.c) void;

pub const CursorFrameInfo = extern struct {
    surface: *Surface,
    duration: u32,

    pub const to_c_ptr = c_non_opaque_conversions(CursorFrameInfo, C.SDL_CursorFrameInfo).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CursorFrameInfo, C.SDL_CursorFrameInfo).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(CursorFrameInfo, C.SDL_CursorFrameInfo).to_c;
    pub const from_c = c_non_opaque_conversions(CursorFrameInfo, C.SDL_CursorFrameInfo).from_c;
};

pub const GpuRenderStateCreateInfo = extern struct {
    fragment_shader: ?*GpuShader = null,
    num_sampler_bindings: i32 = 0,
    sampler_bindings: ?[*]const GpuTextureSamplerBinding = null,
    num_storage_textures: i32 = 0,
    storage_textures: ?[*]const ?*GpuTexture = null,
    num_storage_buffers: i32 = 0,
    storage_buffers: ?[*]const ?*GpuBuffer = null,
    props: PropertiesID = .{},

    pub const to_c_ptr = c_non_opaque_conversions(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo).to_c_ptr_const;
    pub const from_c_ptr = c_non_opaque_conversions(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo).to_c;
    pub const from_c = c_non_opaque_conversions(GpuRenderStateCreateInfo, C.SDL_GPURenderStateCreateInfo).from_c;
};

pub const GpuRenderState = opaque {
    pub const to_c_ptr = c_opaque_conversions(GpuRenderState, C.SDL_GPURenderState).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(GpuRenderState, C.SDL_GPURenderState).to_c_ptr_const;
    pub const from_c_ptr = c_opaque_conversions(GpuRenderState, C.SDL_GPURenderState).from_c_ptr;

    pub fn create(renderer: *Renderer, info: *const GpuRenderStateCreateInfo) Error!*GpuRenderState {
        return ptr_cast_or_fail_err(*GpuRenderState, C.SDL_CreateGPURenderState(renderer.to_c_ptr(), info.to_c_ptr_const()));
    }
    pub fn set_fragment_uniforms(self: *GpuRenderState, slot_index: u32, data: []const u8) Error!void {
        return ok_or_fail_err(C.SDL_SetGPURenderStateFragmentUniforms(self.to_c_ptr(), slot_index, data.ptr, @intCast(data.len)));
    }
    pub fn destroy(self: *GpuRenderState) void {
        C.SDL_DestroyGPURenderState(self.to_c_ptr());
    }
};

pub const StringList = OwnedArray([*:0]u8);

pub const FingerList = struct {
    list: [*]?*const Finger,
    len: usize,

    pub fn slice(self: FingerList) []const ?*const Finger {
        return self.list[0..self.len];
    }
    pub fn free(self: FingerList) void {
        Mem.free(@ptrCast(self.list));
    }
};

pub const RectUtils = struct {
    pub fn has_intersection(a: Rect, b: Rect) bool {
        return C.SDL_HasRectIntersection(@ptrCast(&a), @ptrCast(&b));
    }
    pub fn intersection(a: Rect, b: Rect) ?Rect {
        var result = Rect{};
        if (!C.SDL_GetRectIntersection(@ptrCast(&a), @ptrCast(&b), @ptrCast(&result))) return null;
        return result;
    }
    pub fn union_rect(a: Rect, b: Rect) ?Rect {
        var result = Rect{};
        if (!C.SDL_GetRectUnion(@ptrCast(&a), @ptrCast(&b), @ptrCast(&result))) return null;
        return result;
    }
    pub fn enclosing_points(points: []const Vec2i, clip: ?Rect) ?Rect {
        var result = Rect{};
        const clip_ptr: ?*const C.SDL_Rect = if (clip) |*c| @ptrCast(c) else null;
        if (!C.SDL_GetRectEnclosingPoints(@ptrCast(points.ptr), @intCast(points.len), clip_ptr, @ptrCast(&result))) return null;
        return result;
    }
    pub fn line_intersection(rect: Rect, line: struct { start: Vec2i, end: Vec2i }) ?struct { start: Vec2i, end: Vec2i } {
        var x1 = line.start.x;
        var y1 = line.start.y;
        var x2 = line.end.x;
        var y2 = line.end.y;
        if (!C.SDL_GetRectAndLineIntersection(@ptrCast(&rect), &x1, &y1, &x2, &y2)) return null;
        return .{ .start = .new(x1, y1), .end = .new(x2, y2) };
    }

    pub fn has_intersection_f(a: RectF, b: RectF) bool {
        return C.SDL_HasRectIntersectionFloat(@ptrCast(&a), @ptrCast(&b));
    }
    pub fn intersection_f(a: RectF, b: RectF) ?RectF {
        var result = RectF{};
        if (!C.SDL_GetRectIntersectionFloat(@ptrCast(&a), @ptrCast(&b), @ptrCast(&result))) return null;
        return result;
    }
    pub fn union_f(a: RectF, b: RectF) ?RectF {
        var result = RectF{};
        if (!C.SDL_GetRectUnionFloat(@ptrCast(&a), @ptrCast(&b), @ptrCast(&result))) return null;
        return result;
    }
    pub fn enclosing_points_f(points: []const Vec2f, clip: ?RectF) ?RectF {
        var result = RectF{};
        const clip_ptr: ?*const C.SDL_FRect = if (clip) |*c| @ptrCast(c) else null;
        if (!C.SDL_GetRectEnclosingPointsFloat(@ptrCast(points.ptr), @intCast(points.len), clip_ptr, @ptrCast(&result))) return null;
        return result;
    }
    pub fn line_intersection_f(rect: RectF, line: struct { start: Vec2f, end: Vec2f }) ?struct { start: Vec2f, end: Vec2f } {
        var x1 = line.start.x;
        var y1 = line.start.y;
        var x2 = line.end.x;
        var y2 = line.end.y;
        if (!C.SDL_GetRectAndLineIntersectionFloat(@ptrCast(&rect), &x1, &y1, &x2, &y2)) return null;
        return .{ .start = .new(x1, y1), .end = .new(x2, y2) };
    }
};

pub const AtomicU32 = extern struct {
    val: u32 = 0,

    pub const to_c_ptr = c_non_opaque_conversions(AtomicU32, C.SDL_AtomicU32).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AtomicU32, C.SDL_AtomicU32).from_c_ptr;
    pub const to_c = c_non_opaque_conversions(AtomicU32, C.SDL_AtomicU32).to_c;
    pub const from_c = c_non_opaque_conversions(AtomicU32, C.SDL_AtomicU32).from_c;

    pub fn compare_and_swap(self: *AtomicU32, old_value: u32, new_value: u32) bool {
        return C.SDL_CompareAndSwapAtomicU32(self.to_c_ptr(), old_value, new_value);
    }
    pub fn set(self: *AtomicU32, value: u32) u32 {
        return C.SDL_SetAtomicU32(self.to_c_ptr(), value);
    }
    pub fn get(self: *AtomicU32) u32 {
        return C.SDL_GetAtomicU32(self.to_c_ptr());
    }
    pub fn add(self: *AtomicU32, value: c_int) u32 {
        return C.SDL_AddAtomicU32(self.to_c_ptr(), value);
    }
};

pub const AtomicPointer = extern struct {
    ptr: ?*anyopaque = null,

    pub fn compare_and_swap(self: *AtomicPointer, old_value: ?*anyopaque, new_value: ?*anyopaque) bool {
        return C.SDL_CompareAndSwapAtomicPointer(&self.ptr, old_value, new_value);
    }
    pub fn set(self: *AtomicPointer, value: ?*anyopaque) ?*anyopaque {
        return C.SDL_SetAtomicPointer(&self.ptr, value);
    }
    pub fn get(self: *AtomicPointer) ?*anyopaque {
        return C.SDL_GetAtomicPointer(&self.ptr);
    }
};

pub const SpinLock = extern struct {
    value: c_int = 0,

    pub fn try_lock(self: *SpinLock) bool {
        return C.SDL_TryLockSpinlock(&self.value);
    }
    pub fn lock(self: *SpinLock) void {
        C.SDL_LockSpinlock(&self.value);
    }
    pub fn unlock(self: *SpinLock) void {
        C.SDL_UnlockSpinlock(&self.value);
    }
};

pub const Barriers = struct {
    pub fn release() void {
        C.SDL_MemoryBarrierReleaseFunction();
    }
    pub fn acquire() void {
        C.SDL_MemoryBarrierAcquireFunction();
    }
};

pub const AudioStreamDataCompleteCallback = fn (userdata: ?*anyopaque, buffer: ?*const anyopaque, length: c_int) callconv(.c) void;

pub const Assertion = struct {
    pub fn report(data: *AssertData, function: [:0]const u8, file: [:0]const u8, line: c_int) AssertState {
        return AssertState.from_c(C.SDL_ReportAssertion(data.to_c_ptr(), function.ptr, file.ptr, line));
    }
};

pub const Egl = struct {
    pub fn get_proc_address(proc_name: [:0]const u8) Error!FunctionPointer {
        const ptr = C.SDL_EGL_GetProcAddress(proc_name.ptr);
        if (ptr == null) return Error.SDL_null_value;
        return ptr;
    }
    pub fn get_current_display() ?*EglDisplay {
        return @ptrCast(C.SDL_EGL_GetCurrentDisplay());
    }
    pub fn get_current_config() ?*EglConfig {
        return @ptrCast(C.SDL_EGL_GetCurrentConfig());
    }
    pub fn get_window_surface(window: *Window) ?*EglSurface {
        return @ptrCast(C.SDL_EGL_GetWindowSurface(window.to_c_ptr()));
    }
    pub const AttributeArrayCallback = fn (userdata: ?*anyopaque) callconv(.c) [*c]C.SDL_EGLAttrib;
    pub const IntArrayCallback = fn (userdata: ?*anyopaque, display: C.SDL_EGLDisplay, config: C.SDL_EGLConfig) callconv(.c) [*c]C.SDL_EGLint;
    pub fn set_attribute_callbacks(
        platform_callback: ?*const AttributeArrayCallback,
        surface_callback: ?*const IntArrayCallback,
        context_callback: ?*const IntArrayCallback,
        userdata: ?*anyopaque,
    ) void {
        C.SDL_EGL_SetAttributeCallbacks(@ptrCast(platform_callback), @ptrCast(surface_callback), @ptrCast(context_callback), userdata);
    }
};

test "SDL3_new -> completion layer compiles" {
    std.testing.refAllDecls(Std);
    std.testing.refAllDecls(Math);
    std.testing.refAllDecls(RectUtils);
    std.testing.refAllDecls(AtomicU32);
    std.testing.refAllDecls(AtomicPointer);
    std.testing.refAllDecls(SpinLock);
    std.testing.refAllDecls(Barriers);
    std.testing.refAllDecls(Haptic);
    std.testing.refAllDecls(Joystick);
    std.testing.refAllDecls(Gamepad);
    std.testing.refAllDecls(HidDevice);
    std.testing.refAllDecls(TouchID);
    std.testing.refAllDecls(PenID);
    std.testing.refAllDecls(GpuComputePass);
    std.testing.refAllDecls(Surface);
    std.testing.refAllDecls(Renderer);
    std.testing.refAllDecls(Texture);
    std.testing.refAllDecls(Window);
    std.testing.refAllDecls(FileDialog);
    std.testing.refAllDecls(Audio);
    std.testing.refAllDecls(AudioStream);
    std.testing.refAllDecls(Guid);
    std.testing.refAllDecls(Cursor);
    std.testing.refAllDecls(Mouse);
    std.testing.refAllDecls(System);
    std.testing.refAllDecls(Assertion);
    std.testing.refAllDecls(Logging);
    _ = &App.set_error_v;
    std.testing.refAllDecls(IoStream);
    std.testing.refAllDecls(Egl);
    std.testing.refAllDecls(GpuRenderState);
    std.testing.refAllDecls(CursorFrameInfo);
    std.testing.refAllDecls(GpuRenderStateCreateInfo);
    std.testing.refAllDecls(PinchFingerEvent);
    std.testing.refAllDecls(GpuVulkanOptions);
    std.testing.refAllDecls(GamepadButtonLabel);
}
pub const FileDialog = struct {
    pub fn show_open_file(
        callback: *const FileDialogCallback,
        userdata: ?*anyopaque,
        window: ?*Window,
        filters: []const FileDialogFilter,
        default_location: ?[:0]const u8,
        allow_many: bool,
    ) void {
        const window_ptr: ?*C.SDL_Window = if (window) |w| w.to_c_ptr() else null;
        const location_ptr: ?[*:0]const u8 = if (default_location) |l| l.ptr else null;
        C.SDL_ShowOpenFileDialog(@ptrCast(callback), userdata, window_ptr, @ptrCast(filters.ptr), @intCast(filters.len), location_ptr, allow_many);
    }
    pub fn show_save_file(
        callback: *const FileDialogCallback,
        userdata: ?*anyopaque,
        window: ?*Window,
        filters: []const FileDialogFilter,
        default_location: ?[:0]const u8,
    ) void {
        const window_ptr: ?*C.SDL_Window = if (window) |w| w.to_c_ptr() else null;
        const location_ptr: ?[*:0]const u8 = if (default_location) |l| l.ptr else null;
        C.SDL_ShowSaveFileDialog(@ptrCast(callback), userdata, window_ptr, @ptrCast(filters.ptr), @intCast(filters.len), location_ptr);
    }
    pub fn show_open_folder(
        callback: *const FileDialogCallback,
        userdata: ?*anyopaque,
        window: ?*Window,
        default_location: ?[:0]const u8,
        allow_many: bool,
    ) void {
        const window_ptr: ?*C.SDL_Window = if (window) |w| w.to_c_ptr() else null;
        const location_ptr: ?[*:0]const u8 = if (default_location) |l| l.ptr else null;
        C.SDL_ShowOpenFolderDialog(@ptrCast(callback), userdata, window_ptr, location_ptr, allow_many);
    }
    pub fn show_with_properties(dialog_type: FileDialogType, callback: *const FileDialogCallback, userdata: ?*anyopaque, properties: PropertiesID) void {
        C.SDL_ShowFileDialogWithProperties(dialog_type.to_c(), @ptrCast(callback), userdata, properties.id);
    }
};
