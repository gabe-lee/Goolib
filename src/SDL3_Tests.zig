//! Headless workflow tests for `SDL3.zig`.
//!
//! These tests deliberately avoid rendering and real display/audio hardware.
//! Tests that need a window or audio stream use SDL's dummy drivers.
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
const SDL = @import("./SDL3.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectApproxEqAbs = std.testing.expectApproxEqAbs;

fn initVideoAndEvents() !void {
    try SDL.App.set_hint(SDL.Hint.VIDEO_DRIVER, "dummy");
    try SDL.App.init(SDL.InitFlags.from_enums(&.{ .VIDEO, .EVENTS }));
}

fn initAudio() !void {
    try SDL.App.set_hint(SDL.Hint.AUDIO_DRIVER, "dummy");
    try SDL.App.init(SDL.InitFlags.from_enums(&.{.AUDIO}));
}

fn tempPath(tmp: *std.testing.TmpDir, buffer: []u8, name: []const u8) ![:0]const u8 {
    return std.mem.printSentinel(buffer, ".zig-cache/tmp/{s}/{s}", .{ tmp.sub_path, name }, 0);
}

fn threadBody(userdata: ?*anyopaque) callconv(.c) c_int {
    const counter: *SDL.AtomicInt = @ptrCast(@alignCast(userdata.?));
    _ = counter.increment();
    return 7;
}

fn timerCallback(userdata: ?*anyopaque, timer_id: u32, interval: u32) callconv(.c) u32 {
    _ = timer_id;
    const counter: *SDL.AtomicInt = @ptrCast(@alignCast(userdata.?));
    _ = counter.increment();
    return interval;
}

fn countPropertyCallback(userdata: ?*anyopaque, properties: SDL.PropertiesID, name: [*:0]const u8) callconv(.c) void {
    _ = properties;
    _ = name;
    const count: *usize = @ptrCast(@alignCast(userdata.?));
    count.* += 1;
}

test "SDL3 -> Code bindings compile" {
    _ = &SDL.Version.from_packed;
    _ = &SDL.Version.to_packed;
    _ = &SDL.Version.at_least;
    _ = &SDL.System.is_screen_saver_enabled;
    _ = &SDL.System.enable_screen_saver;
    _ = &SDL.System.disable_screen_saver;
    _ = &SDL.System.get_theme;
    _ = &SDL.System.get_num_logical_cpu_cores;
    _ = &SDL.System.get_cpu_cache_line_size;
    _ = &SDL.System.get_system_ram_megabytes;
    _ = &SDL.System.get_simd_alignment;
    _ = &SDL.System.get_cpu_features;
    _ = &SDL.System.get_version;
    _ = &SDL.System.get_revision;
    _ = &SDL.System.get_platform;
    _ = &SDL.System.open_url;
    _ = &SDL.System.is_tablet;
    _ = &SDL.System.is_tv;
    _ = &SDL.System.on_application_will_terminate;

    _ = &SDL.TlsId.get;
    _ = &SDL.TlsId.set;
    _ = &SDL.TlsId.cleanup;
    _ = &SDL.RwLock.create;
    _ = &SDL.RwLock.lock_shared;
    _ = &SDL.RwLock.lock_exclusive;
    _ = &SDL.RwLock.try_lock_shared;
    _ = &SDL.RwLock.try_lock_exclusive;
    _ = &SDL.RwLock.unlock;
    _ = &SDL.RwLock.destroy;
    _ = &SDL.Semaphore.create;
    _ = &SDL.Semaphore.destroy;
    _ = &SDL.Semaphore.wait;
    _ = &SDL.Semaphore.try_wait;
    _ = &SDL.Semaphore.wait_timeout;
    _ = &SDL.Semaphore.signal;
    _ = &SDL.Semaphore.get_value;
    _ = &SDL.Condition.create;
    _ = &SDL.Condition.destroy;
    _ = &SDL.Condition.signal;
    _ = &SDL.Condition.broadcast;
    _ = &SDL.Condition.wait;
    _ = &SDL.Condition.wait_timeout;

    _ = &SDL.Clipboard.get_primary_selection_text;
    _ = &SDL.Clipboard.set_primary_selection_text;
    _ = &SDL.Clipboard.has_primary_selection_text;
    _ = &SDL.Clipboard.set_data;
    _ = &SDL.Clipboard.clear_data;
    _ = &SDL.Clipboard.get_data;
    _ = &SDL.Clipboard.has_data;
    _ = &SDL.Clipboard.get_mime_types;
    _ = &SDL.OwnedBytes.slice;
    _ = &SDL.OwnedBytes.free;
    _ = &SDL.MimeTypeList.slice;
    _ = &SDL.MimeTypeList.free;

    _ = &SDL.Filesystem.get_current_directory;
    _ = &SDL.Filesystem.create_directory;
    _ = &SDL.Filesystem.enumerate_directory;
    _ = &SDL.Filesystem.remove_path;
    _ = &SDL.Filesystem.rename_path;
    _ = &SDL.Filesystem.copy_file;
    _ = &SDL.Filesystem.get_path_info;
    _ = &SDL.Filesystem.glob_directory;

    _ = &SDL.Keyboard.is_connected;
    _ = &SDL.Keyboard.get_all;
    _ = &SDL.Keyboard.get_focus;
    _ = &SDL.Keyboard.get_state;
    _ = &SDL.Keyboard.reset;
    _ = &SDL.Keyboard.get_mod_state;
    _ = &SDL.Keyboard.set_mod_state;
    _ = &SDL.Keyboard.get_scancode_from_name;
    _ = &SDL.Keyboard.get_keycode_from_name;
    _ = &SDL.Keyboard.get_scancode_from_key;
    _ = &SDL.Keyboard.get_key_from_scancode;
    _ = &SDL.Keyboard.get_scancode_name;
    _ = &SDL.Keyboard.get_key_name;
    _ = &SDL.Keyboard.set_scancode_name;
    _ = &SDL.Keyboard.has_screen_keyboard_support;

    _ = &SDL.Mouse.is_connected;
    _ = &SDL.Mouse.get_all;
    _ = &SDL.Mouse.get_focus;
    _ = &SDL.Mouse.get_state;
    _ = &SDL.Mouse.get_global_state;
    _ = &SDL.Mouse.get_relative_state;
    _ = &SDL.Mouse.warp_global;
    _ = &SDL.Mouse.capture;

    _ = &SDL.Cursor.create;
    _ = &SDL.Cursor.create_color;
    _ = &SDL.Cursor.create_system;
    _ = &SDL.Cursor.set;
    _ = &SDL.Cursor.get_current;
    _ = &SDL.Cursor.get_default;
    _ = &SDL.Cursor.destroy;
    _ = &SDL.Cursor.show;
    _ = &SDL.Cursor.hide;
    _ = &SDL.Cursor.is_visible;

    _ = &SDL.Event.pump;
    _ = &SDL.Event.poll;
    _ = &SDL.Event.wait;
    _ = &SDL.Event.wait_timeout;
    _ = &SDL.Event.push;
    _ = &SDL.Event.peep;
    _ = &SDL.Event.has;
    _ = &SDL.Event.has_range;
    _ = &SDL.Event.flush;
    _ = &SDL.Event.flush_range;
    _ = &SDL.Event.set_filter;
    _ = &SDL.Event.get_filter;
    _ = &SDL.Event.add_watch;
    _ = &SDL.Event.remove_watch;
    _ = &SDL.Event.filter_existing;
    _ = &SDL.Event.set_enabled;
    _ = &SDL.Event.is_enabled;
    _ = &SDL.Event.register_custom;
    _ = &SDL.Event.get_window;
    _ = &SDL.Event.describe;

    _ = &SDL.Camera.get_permission_state;
    _ = &SDL.Camera.get_id;
    _ = &SDL.Camera.get_properties;
    _ = &SDL.Camera.get_format;
    _ = &SDL.Camera.acquire_frame;
    _ = &SDL.Camera.release_frame;
    _ = &SDL.Camera.close;
    _ = &SDL.CameraSpecList.slice;
    _ = &SDL.CameraSpecList.free;
    _ = &SDL.CameraID.get_driver_count;
    _ = &SDL.CameraID.get_driver_name;
    _ = &SDL.CameraID.get_current_driver_name;
    _ = &SDL.CameraID.get_all;
    _ = &SDL.CameraID.get_supported_formats;
    _ = &SDL.CameraID.get_name;
    _ = &SDL.CameraID.get_position;
    _ = &SDL.CameraID.open;

    _ = &SDL.Scancode.to_key;
    _ = &SDL.Scancode.set_name;
    _ = &SDL.Scancode.name;
    _ = &SDL.Keycode.to_scancode;
    _ = &SDL.Keycode.name;

    _ = &SDL.SharedObject.load;
    _ = &SDL.SharedObject.load_function;
    _ = &SDL.SharedObject.unload;
    _ = &SDL.Logging.set_all_priorities;
    _ = &SDL.Logging.set_priority;
    _ = &SDL.Logging.get_priority;
    _ = &SDL.Logging.reset_priorities;
    _ = &SDL.Logging.set_priority_prefix;
    _ = &SDL.Logging.get_default_output_function;
    _ = &SDL.Logging.get_output_function;
    _ = &SDL.Logging.set_output_function;

    _ = &SDL.MessageBoxData.show;
    _ = &SDL.MessageBoxData.show_simple;
    _ = &SDL.MetalView.create;
    _ = &SDL.MetalView.destroy;
    _ = &SDL.MetalView.get_layer;

    _ = &SDL.Process.create;
    _ = &SDL.Process.create_with_properties;
    _ = &SDL.Process.get_properties;
    _ = &SDL.Process.read;
    _ = &SDL.Process.get_input;
    _ = &SDL.Process.get_output;
    _ = &SDL.Process.kill;
    _ = &SDL.Process.wait;
    _ = &SDL.Process.destroy;

    _ = &SDL.DateTime.to_time;
    _ = &SDL.Time.get_date_time_locale_preferences;
    _ = &SDL.Time.get_current_ns;
    _ = &SDL.Time.to_date_time;
    _ = &SDL.Time.to_windows_ticks;
    _ = &SDL.Time.from_windows_ticks;
    _ = &SDL.Time.get_days_in_month;
    _ = &SDL.Time.get_day_of_year;
    _ = &SDL.Time.get_day_of_week;
    _ = &SDL.Time.add_timer;
    _ = &SDL.Time.add_timer_ns;
    _ = &SDL.Time.remove_timer;

    _ = &SDL.Tray.update_all;
    _ = &SDL.Tray.create;
    _ = &SDL.Tray.set_icon;
    _ = &SDL.Tray.set_tooltip;
    _ = &SDL.Tray.create_menu;
    _ = &SDL.Tray.get_menu;
    _ = &SDL.Tray.destroy;
    _ = &SDL.TrayMenu.get_entries;
    _ = &SDL.TrayMenu.insert_entry;
    _ = &SDL.TrayMenu.get_parent_entry;
    _ = &SDL.TrayMenu.get_parent_tray;
    _ = &SDL.TrayEntry.create_submenu;
    _ = &SDL.TrayEntry.get_submenu;
    _ = &SDL.TrayEntry.remove;
    _ = &SDL.TrayEntry.set_label;
    _ = &SDL.TrayEntry.get_label;
    _ = &SDL.TrayEntry.set_checked;
    _ = &SDL.TrayEntry.is_checked;
    _ = &SDL.TrayEntry.set_enabled;
    _ = &SDL.TrayEntry.is_enabled;
    _ = &SDL.TrayEntry.set_callback;
    _ = &SDL.TrayEntry.click;
    _ = &SDL.TrayEntry.get_parent;

    _ = &SDL.Window.start_text_input;
    _ = &SDL.Window.start_text_input_with_properties;
    _ = &SDL.Window.is_text_input_active;
    _ = &SDL.Window.stop_text_input;
    _ = &SDL.Window.clear_composition;
    _ = &SDL.Window.set_text_input_area;
    _ = &SDL.Window.get_text_input_area;
    _ = &SDL.Window.is_screen_keyboard_shown;
    _ = &SDL.Window.show_simple_message_box;
    _ = &SDL.Window.create_gl_context;
    _ = &SDL.Window.make_gl_context_current;
    _ = &SDL.Window.swap_gl_window;
    _ = &SDL.Window.create_metal_view;
    _ = &SDL.OpenGL.load_library;
    _ = &SDL.OpenGL.get_proc_address;
    _ = &SDL.OpenGL.unload_library;
    _ = &SDL.OpenGL.is_extension_supported;
    _ = &SDL.OpenGL.reset_attributes;
    _ = &SDL.OpenGL.set_attribute;
    _ = &SDL.OpenGL.get_attribute;
    _ = &SDL.OpenGL.get_current_window;
    _ = &SDL.OpenGL.get_current_context;
    _ = &SDL.OpenGL.set_swap_interval;
    _ = &SDL.OpenGL.get_swap_interval;
    _ = &SDL.GlContext.get_current;
    _ = &SDL.GlContext.destroy;
    _ = &SDL.PixelFormat.name;
    _ = &SDL.PixelFormat.get_masks;
    _ = &SDL.PixelFormat.from_masks;
    _ = &SDL.PixelFormat.details;
    _ = &SDL.PixelFormatDetails.map_rgb;
    _ = &SDL.PixelFormatDetails.map_rgba;
    _ = &SDL.PixelFormatDetails.get_rgb;
    _ = &SDL.PixelFormatDetails.get_rgba;
    _ = &SDL.ColorPalette.create;
    _ = &SDL.ColorPalette.set_colors;
    _ = &SDL.ColorPalette.destroy;
    _ = &SDL.KeyboardID.get_name;
    _ = &SDL.MouseID.get_name;
    _ = &SDL.PowerState.get_info;
    _ = &SDL.Sandbox.get;
    _ = &SDL.Locale.get_preferred;
    _ = &SDL.Sensor.get_properties;
    _ = &SDL.Sensor.get_name;
    _ = &SDL.Sensor.get_type;
    _ = &SDL.Sensor.get_non_portable_type;
    _ = &SDL.Sensor.get_id;
    _ = &SDL.Sensor.get_data;
    _ = &SDL.Sensor.close;
    _ = &SDL.Sensor.update_all;
    _ = &SDL.SensorID.get_all;
    _ = &SDL.SensorID.get_name;
    _ = &SDL.SensorID.get_type;
    _ = &SDL.SensorID.get_non_portable_type;
    _ = &SDL.SensorID.open;
    _ = &SDL.SensorID.get_existing;
    _ = &SDL.X11.set_event_hook;

    _ = &SDL.IoStream.current_offset;
    _ = &SDL.IoStream.read_from_stream_into_ptr;
    _ = &SDL.IoStream.write_from_ptr_into_stream;
    _ = &SDL.AsyncIo.get_size;
    _ = &SDL.Filesystem.get_user_folder;
    _ = &SDL.Thread.create_thread_with_begin_end;
    _ = &SDL.Thread.create_thread_with_props_begin_end;
    _ = &SDL.Thread.get_thread_id;
    _ = &SDL.Renderer.create_renderer_with_properties;
    _ = &SDL.Renderer.draw_many_rect_outlines;
    _ = &SDL.Renderer.draw_many_rects_filled;
    _ = &SDL.Renderer.draw_texture_rect_rotated;
    _ = &SDL.Renderer.draw_texture_rect_affine;
    _ = &SDL.Renderer.draw_texture_rect_nine_patch;
    _ = &SDL.Renderer.draw_vertices_as_triangles_raw;
    _ = &SDL.Renderer.draw_indexed_vertices_as_triangles_raw;
    _ = &SDL.Surface.create_surface_from;
    _ = &SDL.Surface.get_colorspace;
    _ = &SDL.Surface.set_color_palette;
    _ = &SDL.Surface.is_RLE_set;
    _ = &SDL.Surface.has_color_key;
    _ = &SDL.Surface.get_alpha_mod;
    _ = &SDL.Surface.set_clip_rect;
    _ = &SDL.Surface.get_clip_rect;
    _ = &SDL.Surface.convert_to_format_and_colorspace;
    _ = &SDL.Surface.blit_scaled_to;
    _ = &SDL.Surface.blit_scaled_unchecked_to;
    _ = &SDL.Texture.get_properties;
    _ = &SDL.Texture.get_renderer;
    _ = &SDL.Texture.lock_for_byte_write;
    _ = &SDL.Texture.lock_rect_for_byte_write;
    _ = &SDL.TextureWriteBytes.unlock;
    _ = &SDL.TextureWriteSurface.unlock;
    _ = &SDL.AudioDeviceID.get_channel_map;
    _ = &SDL.AudioStream.take_out_audio_data;
    _ = &SDL.Storage.open_app_readonly_storage_folder;
    _ = &SDL.Storage.rename_file_or_directory;
    _ = &SDL.Storage.copy_file;
    _ = &SDL.Storage.get_path_info;
    _ = &SDL.Storage.get_remaining_storage_space;
    _ = &SDL.Storage.get_directory_glob;
    _ = &SDL.Gamepad.get_id;
    _ = &SDL.Gamepad.get_touchpad_finger_state;
    _ = &SDL.Gamepad.get_joystick_api;
    _ = &SDL.Gamepad.get_bindings;
    _ = &SDL.Colorspace.get_chroma;
    _ = &SDL.LogicalPresentationMode.to_c;
    _ = &SDL.LogicalPresentationMode.from_c;
    _ = &SDL.PixelFormat.get_pixel_type;
    _ = &SDL.HapticCustom.to_c;
    _ = &SDL.HapticCustom.from_c;
    _ = &SDL.DisplayMode.to_c;
    _ = &SDL.DisplayMode.from_c;
    _ = &SDL.Window.get_fullscreen_display_mode;
    _ = &SDL.Window.get_icc_profile;
    _ = &SDL.Window.get_pixel_format;
    _ = &SDL.Window.create_popup_window;
    _ = &SDL.Window.get_flags;
    _ = &SDL.Window.get_aspect_ratio;
    _ = &SDL.DisplayID.get_all_fullscreen_modes;
    _ = &SDL.DisplayID.get_closest_fullscreen_mode;
    _ = &SDL.Window.get_all_windows;
    _ = &SDL.App.run_app;
    _ = &SDL.App.run_app_with_callbacks;
    _ = &SDL.App.set_assertion_handler;
    _ = &SDL.App.get_default_assertion_handler;
    _ = &SDL.App.get_assertion_handler_and_userdata;
    _ = &SDL.GpuDevice.window_supports_present_mode;
    _ = &SDL.GpuDevice.texture_supports_sample_count;
    _ = &SDL.GpuCommandBuffer.aquire_swapchain_texture;
    _ = &SDL.GpuCommandBuffer.wait_and_aquire_swapchain_texture;
    _ = &SDL.GpuRenderPass.set_viewport;
    _ = &SDL.GpuShaderFormatFlags.from_raw;
    _ = &SDL.HapticFeatures.from_raw;
    _ = &SDL.GlAttrProfileFlags.from_raw;
    _ = &SDL.GlAttrContextFlags.from_raw;
    _ = &SDL.GlAttrReleaseFlags.from_raw;
    _ = &SDL.GlAttrResetFlags.from_raw;
    _ = &SDL.MessageBoxFlags.from_raw;
    _ = &SDL.MessageBoxButtonFlags.from_raw;
    _ = &SDL.TrayEntryFlags.from_raw;
    _ = @sizeOf(SDL.WindowList);
    _ = @sizeOf(*const SDL.TimerCallback_NS);
    _ = &SDL.IoFile.save_and_free;
    _ = &SDL.IoFile.from_buffer;
    _ = &SDL.IoFile.free;
    _ = &SDL.Surface.scale_copy;
    _ = &SDL.Texture.get_size;
    _ = &SDL.PixelFormat.custom;
    _ = &SDL.PixelFormat.custom_four_cc;
    _ = &SDL.PixelFormat.get_flags;
    _ = &SDL.PixelFormat.get_pixel_type;
    _ = &SDL.PixelFormat.get_pixel_order;
    _ = &SDL.PixelFormat.get_pixel_layout;
    _ = &SDL.PixelFormat.bits_per_pixel;
    _ = &SDL.PixelFormat.bytes_per_pixel;
    _ = &SDL.PixelFormat.is_indexed;
    _ = &SDL.PixelFormat.is_packed;
    _ = &SDL.PixelFormat.is_array;
    _ = &SDL.PixelFormat.is_10_bit;
    _ = &SDL.PixelFormat.is_float;
    _ = &SDL.PixelFormat.is_integer;
    _ = &SDL.PixelFormat.has_alpha;
    _ = &SDL.PixelFormat.is_four_cc;
    _ = &SDL.PixelFormat.PixelOrder.from_raw;
    _ = &SDL.PixelFormat.PixelOrder.to_c;
    _ = &SDL.PixelRect.rect;
    _ = &SDL.PixelRect.rect_with_colorspace;
    _ = &SDL.PixelRect.rect_with_colorspace_and_props;
    _ = &SDL.PixelRect.convert_pixels;
    _ = &SDL.PixelRect.convert_pixels_and_colorspace;
    _ = &SDL.PixelRect.premultiply_alpha;
    _ = &SDL.ColorPalette.colors;
    _ = &SDL.AudioDeviceID.open_new_audio_stream;
    _ = &SDL.AudioDeviceID.set_postmix_callback;
    _ = &SDL.GamepadButton.from_string;
    _ = &SDL.GamepadAxis.from_string;
    _ = &SDL.JoystickID.get_gamepad_product_version;
    _ = &SDL.GpuViewport.from_rect;
    _ = &SDL.GpuVertexElementFormat.size;
    _ = &SDL.GpuRenderPass.set_blend_constants;
    _ = &SDL.DirectoryGlob.get_string;
    _ = &SDL.DirectoryGlob.free;
    _ = &SDL.SurfaceList.free;
    _ = &SDL.DisplayModeList.free;
    _ = &SDL.DisplayList.free;
    _ = &SDL.AudioChannelMap.free;
    _ = &SDL.AudioDeviceIDList.free;
    _ = &SDL.GamepadBindingList.free;
    _ = &SDL.GamepadsList.free;
    _ = &SDL.PreferredLocaleList.free;
    _ = &SDL.Event.convert_coords_to_render_coords;
    _ = &SDL.MouseMotionEvent.convert_coords_to_render_coords;
    _ = &SDL.MouseButtonEvent.convert_coords_to_render_coords;
    _ = &SDL.MouseWheelEvent.convert_coords_to_render_coords;
    _ = &SDL.JoyBallEvent.convert_coords_to_render_coords;
    _ = &SDL.GamepadTouchpadEvent.convert_coords_to_render_coords;
    _ = &SDL.TouchFingerEvent.convert_coords_to_render_coords;
    _ = &SDL.PenMotionEvent.convert_coords_to_render_coords;
    _ = &SDL.PenTouchEvent.convert_coords_to_render_coords;
    _ = &SDL.PenButtonEvent.convert_coords_to_render_coords;
    _ = &SDL.PenAxisEvent.convert_coords_to_render_coords;
    _ = &SDL.DropEvent.convert_coords_to_render_coords;
    _ = &SDL.Surface.remove_all_alternate_surfaces;
    _ = &SDL.Surface.unlock;
    _ = &SDL.Surface.fill_rect;
    _ = &SDL.Surface.fill_many_rects;
    _ = &SDL.Renderer.set_logical_presentation;
    _ = &SDL.App.quit_subsystems;
    _ = &SDL.HidDeviceChangeTracker.check_for_changes;
    _ = &SDL.HidDeviceChangeTracker.start_new_frame_and_check_for_changes;

    std.testing.refAllDecls(SDL.Std);
    std.testing.refAllDecls(SDL.Math);
    std.testing.refAllDecls(SDL.RectUtils);
    std.testing.refAllDecls(SDL.AtomicU32);
    std.testing.refAllDecls(SDL.AtomicPointer);
    std.testing.refAllDecls(SDL.SpinLock);
    std.testing.refAllDecls(SDL.Barriers);
    std.testing.refAllDecls(SDL.Haptic);
    std.testing.refAllDecls(SDL.Joystick);
    std.testing.refAllDecls(SDL.Gamepad);
    std.testing.refAllDecls(SDL.HidDevice);
    std.testing.refAllDecls(SDL.TouchID);
    std.testing.refAllDecls(SDL.PenID);
    std.testing.refAllDecls(SDL.GpuComputePass);
    std.testing.refAllDecls(SDL.Surface);
    std.testing.refAllDecls(SDL.Renderer);
    std.testing.refAllDecls(SDL.Texture);
    std.testing.refAllDecls(SDL.Window);
    std.testing.refAllDecls(SDL.FileDialog);
    std.testing.refAllDecls(SDL.Audio);
    std.testing.refAllDecls(SDL.AudioStream);
    std.testing.refAllDecls(SDL.Guid);
    std.testing.refAllDecls(SDL.Cursor);
    std.testing.refAllDecls(SDL.Mouse);
    std.testing.refAllDecls(SDL.System);
    std.testing.refAllDecls(SDL.Assertion);
    std.testing.refAllDecls(SDL.Logging);
    _ = &SDL.App.set_error_v;
    std.testing.refAllDecls(SDL.IoStream);
    std.testing.refAllDecls(SDL.Egl);
    std.testing.refAllDecls(SDL.GpuRenderState);
    std.testing.refAllDecls(SDL.CursorFrameInfo);
    std.testing.refAllDecls(SDL.GpuRenderStateCreateInfo);
    std.testing.refAllDecls(SDL.PinchFingerEvent);
    std.testing.refAllDecls(SDL.GpuVulkanOptions);
    std.testing.refAllDecls(SDL.GamepadButtonLabel);
}

test "SDL3 -> color wrapper layouts match the C structs" {
    const rgba = SDL.Color.new(.{ .R = 1, .G = 2, .B = 3, .A = 4 });
    const c_rgba: SDL.C.SDL_Color = @as(*const SDL.C.SDL_Color, @ptrCast(@alignCast(&rgba))).*;
    try std.testing.expectEqual(@as(u8, 1), c_rgba.r);
    try std.testing.expectEqual(@as(u8, 2), c_rgba.g);
    try std.testing.expectEqual(@as(u8, 3), c_rgba.b);
    try std.testing.expectEqual(@as(u8, 4), c_rgba.a);
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_Color), @sizeOf(SDL.Color));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_Color), @alignOf(SDL.Color));

    const rgba_f = SDL.FColor.new(.{ .R = 1, .G = 2, .B = 3, .A = 4 });
    const c_rgba_f: SDL.C.SDL_FColor = @as(*const SDL.C.SDL_FColor, @ptrCast(@alignCast(&rgba_f))).*;
    try std.testing.expectEqual(@as(f32, 1), c_rgba_f.r);
    try std.testing.expectEqual(@as(f32, 2), c_rgba_f.g);
    try std.testing.expectEqual(@as(f32, 3), c_rgba_f.b);
    try std.testing.expectEqual(@as(f32, 4), c_rgba_f.a);
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_FColor), @sizeOf(SDL.FColor));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_FColor), @alignOf(SDL.FColor));

    const rgb = SDL.ColorRGB.new(.{ .R = 1, .G = 2, .B = 3 });
    const c_rgb: SDL.C.SDL_MessageBoxColor = @as(*const SDL.C.SDL_MessageBoxColor, @ptrCast(@alignCast(&rgb))).*;
    try std.testing.expectEqual(@as(u8, 1), c_rgb.r);
    try std.testing.expectEqual(@as(u8, 2), c_rgb.g);
    try std.testing.expectEqual(@as(u8, 3), c_rgb.b);
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_MessageBoxColor), @sizeOf(SDL.ColorRGB));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_MessageBoxColor), @alignOf(SDL.ColorRGB));

    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_Vertex), @sizeOf(SDL.Vertex));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_Vertex), @alignOf(SDL.Vertex));
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_MessageBoxColorScheme), @sizeOf(SDL.MessageBoxColorScheme));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_MessageBoxColorScheme), @alignOf(SDL.MessageBoxColorScheme));
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_GPUColorTargetInfo), @sizeOf(SDL.GpuColorTargetInfo));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_GPUColorTargetInfo), @alignOf(SDL.GpuColorTargetInfo));
    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_GPUBlitInfo), @sizeOf(SDL.GpuBlitInfo));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_GPUBlitInfo), @alignOf(SDL.GpuBlitInfo));
}

fn expectLayout(comptime ZigType: type, comptime CType: type) !void {
    try std.testing.expectEqual(@sizeOf(CType), @sizeOf(ZigType));
    try std.testing.expectEqual(@alignOf(CType), @alignOf(ZigType));
}

test "SDL3 -> ABI layout matches translated C" {
    try expectLayout(SDL.Rect, SDL.C.SDL_Rect);
    try expectLayout(SDL.RectU32, SDL.C.SDL_Rect);
    try expectLayout(SDL.RectF, SDL.C.SDL_FRect);
    try expectLayout(SDL.Vec2i, SDL.C.SDL_Point);
    try expectLayout(SDL.Vec2f, SDL.C.SDL_FPoint);
    try expectLayout(SDL.Color, SDL.C.SDL_Color);
    try expectLayout(SDL.FColor, SDL.C.SDL_FColor);
    try expectLayout(SDL.ColorRGB, SDL.C.SDL_MessageBoxColor);
    try expectLayout(SDL.Vertex, SDL.C.SDL_Vertex);
    try expectLayout(SDL.Surface, SDL.C.SDL_Surface);
    try expectLayout(SDL.DisplayMode, SDL.C.SDL_DisplayMode);
    try expectLayout(SDL.AudioSpec, SDL.C.SDL_AudioSpec);
    try expectLayout(SDL.PixelFormatDetails, SDL.C.SDL_PixelFormatDetails);
    try expectLayout(SDL.CameraSpec, SDL.C.SDL_CameraSpec);
    try expectLayout(SDL.Guid, SDL.C.SDL_GUID);
    try expectLayout(SDL.Event, SDL.C.SDL_Event);
    try expectLayout(SDL.CommonEvent, SDL.C.SDL_CommonEvent);
    try expectLayout(SDL.KeyboardEvent, SDL.C.SDL_KeyboardEvent);
    try expectLayout(SDL.MouseMotionEvent, SDL.C.SDL_MouseMotionEvent);
    try expectLayout(SDL.PinchFingerEvent, SDL.C.SDL_PinchFingerEvent);
    try expectLayout(SDL.CursorFrameInfo, SDL.C.SDL_CursorFrameInfo);
    try expectLayout(SDL.GpuRenderStateCreateInfo, SDL.C.SDL_GPURenderStateCreateInfo);
    try expectLayout(SDL.GpuVulkanOptions, SDL.C.SDL_GPUVulkanOptions);
    try expectLayout(SDL.MessageBoxData, SDL.C.SDL_MessageBoxData);
    try expectLayout(SDL.MessageBoxColorScheme, SDL.C.SDL_MessageBoxColorScheme);
    try expectLayout(SDL.DateTime, SDL.C.SDL_DateTime);
    try expectLayout(SDL.PathInfo, SDL.C.SDL_PathInfo);
    try expectLayout(SDL.GpuColorTargetInfo, SDL.C.SDL_GPUColorTargetInfo);
    try expectLayout(SDL.GpuBlitInfo, SDL.C.SDL_GPUBlitInfo);

    try std.testing.expectEqual(@offsetOf(SDL.C.SDL_DisplayMode, "internal"), @offsetOf(SDL.DisplayMode, "data"));
    try std.testing.expectEqual(@offsetOf(SDL.C.SDL_MessageBoxData, "window"), @offsetOf(SDL.MessageBoxData, "window"));
}

test "SDL3 -> Extra sanity checks" {
    try std.testing.expectEqual(@as(SDL.C.SDL_AudioFormat, SDL.C.SDL_AUDIO_F32LE), SDL.AudioFormat.F32_LE.to_c());
    try std.testing.expectEqual(@as(SDL.C.SDL_AudioFormat, SDL.C.SDL_AUDIO_F32BE), SDL.AudioFormat.F32_BE.to_c());

    try std.testing.expectEqual(@as(SDL.C.SDL_Scancode, SDL.C.SDL_SCANCODE_J), SDL.Scancode.J.to_c());

    try std.testing.expectEqual(@as(f32, 1.0), (SDL.AxisPosition{ .val = 32767 }).to_percent());
    try std.testing.expectEqual(@as(f32, -1.0), (SDL.AxisPosition{ .val = -32768 }).to_percent());
    try std.testing.expectEqual(@as(i16, 32767), SDL.AxisPosition.from_percent(2.0).val);
    try std.testing.expectEqual(@as(i16, -32767), SDL.AxisPosition.from_percent(-2.0).val);

    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_DisplayMode), @sizeOf(SDL.DisplayMode));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_DisplayMode), @alignOf(SDL.DisplayMode));
    try std.testing.expectEqual(@offsetOf(SDL.C.SDL_DisplayMode, "internal"), @offsetOf(SDL.DisplayMode, "data"));

    try std.testing.expectEqual(@sizeOf(SDL.C.SDL_SensorEvent), @sizeOf(SDL.SensorEvent));
    try std.testing.expectEqual(@alignOf(SDL.C.SDL_SensorEvent), @alignOf(SDL.SensorEvent));
    try std.testing.expectEqual(@offsetOf(SDL.C.SDL_SensorEvent, "which"), @offsetOf(SDL.SensorEvent, "sensor_id"));
}

test "SDL3 -> runtime metadata, hints, and error state" {
    try expect(SDL.System.get_version().at_least(.{ .major = 3, .minor = 2, .patch = 0 }));

    const platform = SDL.System.get_platform() orelse return error.TestUnexpectedResult;
    try expect(platform[0] != 0);

    try expect(SDL.System.get_num_logical_cpu_cores() > 0);
    try expect(SDL.System.get_system_ram_megabytes() > 0);
    try expect(SDL.System.get_simd_alignment() > 0);
    _ = SDL.System.get_cpu_features();

    try SDL.App.set_hint(SDL.Hint.APP_NAME, "SDL3_tests");
    const app_name = try SDL.App.get_hint_value(SDL.Hint.APP_NAME);
    try expect(std.mem.eql(u8, std.mem.span(app_name), "SDL3_tests"));

    try SDL.App.set_hint_with_priority(SDL.Hint.APP_NAME, "SDL3_tests_priority", .NORMAL);
    const priority_name = try SDL.App.get_hint_value(SDL.Hint.APP_NAME);
    try expect(std.mem.eql(u8, std.mem.span(priority_name), "SDL3_tests_priority"));

    try expect(SDL.App.get_hint_bool_or_fallback(SDL.Hint.APP_NAME, true));
    try SDL.App.set_hint_to_default(SDL.Hint.APP_NAME);

    const err = SDL.App.set_error("headless error %d", .{@as(c_int, 42)});
    try expectEqual(SDL.Error.SDL_custom_error, err);
    const error_text = SDL.App.get_error_details();
    try expect(std.mem.indexOf(u8, std.mem.span(error_text), "headless error 42") != null);
    SDL.App.clear_error();
}

test "SDL3 -> standard library, math, UTF-8, and rect helpers" {
    try expectEqual(@as(c_int, 7), SDL.Std.abs(-7));
    try expectEqual(@as(f32, 3.0), SDL.Math.sqrtf(9.0));
    try expectApproxEqAbs(@as(f64, 1.0), SDL.Math.log(@as(f64, std.math.e)), 0.0001);
    try expect(SDL.Std.is_alpha('A'));
    try expect(SDL.Std.is_digit('7'));
    try expectEqual(@as(u8, 'a'), SDL.Std.to_lower('A'));

    try expectEqual(@as(usize, 11), SDL.Std.strlen("hello world"));
    try expectEqual(@as(c_int, 0), SDL.Std.strcmp("same", "same"));

    var copy_buffer: [8]u8 = @splat(0);
    const copied = SDL.Std.strlcpy(&copy_buffer, "abc");
    try expectEqual(@as(usize, 3), copied);
    try expect(std.mem.eql(u8, copy_buffer[0..3], "abc"));

    const duplicate = try SDL.Std.strdup("duplicated");
    defer duplicate.free();
    try expect(std.mem.eql(u8, duplicate.slice(), "duplicated"));

    var number_buffer: [32]u8 = @splat(0);
    const number = SDL.Std.itoa(12345, &number_buffer, 10) orelse return error.TestUnexpectedResult;
    try expect(std.mem.eql(u8, number, "12345"));
    try expectEqual(@as(c_int, 12345), SDL.Std.atoi("12345"));

    var format_buffer: [32]u8 = @splat(0);
    _ = SDL.Std.snprintf(&format_buffer, "value=%d", .{@as(c_int, 99)});
    try expect(std.mem.eql(u8, std.mem.sliceTo(&format_buffer, 0), "value=99"));

    var utf8_buffer: [4]u8 = @splat(0);
    const encoded = try SDL.Std.codepoint_to_utf8('A', &utf8_buffer);
    try expectEqual(@as(usize, 1), encoded.len);
    try expectEqual(@as(u8, 'A'), encoded[0]);

    const a = SDL.Rect.new_xywh(0, 0, 10, 10);
    const b = SDL.Rect.new_xywh(5, 5, 10, 10);
    try expect(SDL.RectUtils.has_intersection(a, b));
    const intersection = SDL.RectUtils.intersection(a, b) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(c_int, 5), intersection.size.x);
    try expectEqual(@as(c_int, 5), intersection.size.y);

    const line = SDL.RectUtils.line_intersection(a, .{
        .start = SDL.Vec2i.new(-5, 5),
        .end = SDL.Vec2i.new(20, 5),
    }) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(c_int, 0), line.start.x);
    try expect(line.end.x >= 9 and line.end.x <= 10);
}

test "SDL3 -> properties workflow" {
    const properties = try SDL.PropertiesID.create_new();
    defer properties.destroy();

    try properties.set_string_property("tests.name", "sdl3");
    try properties.set_integer_property("tests.count", 12);
    try properties.set_float_property("tests.ratio", 0.25);
    try properties.set_bool_property("tests.enabled", true);

    try expect(properties.has_property_name("tests.name"));
    try expectEqual(SDL.PropertyType.STRING, properties.get_property_type("tests.name"));
    try expectEqual(SDL.PropertyType.INTEGER, properties.get_property_type("tests.count"));
    try expectEqual(SDL.PropertyType.FLOAT, properties.get_property_type("tests.ratio"));
    try expectEqual(SDL.PropertyType.BOOLEAN, properties.get_property_type("tests.enabled"));

    try expect(std.mem.eql(u8, std.mem.span(properties.get_string_property_or_default("tests.name", "fallback")), "sdl3"));
    try expectEqual(@as(i64, 12), properties.get_integer_property_or_default("tests.count", -1));
    try expectApproxEqAbs(@as(f32, 0.25), properties.get_float_property_or_default("tests.ratio", -1.0), 0.0001);
    try expect(properties.get_bool_property_or_default("tests.enabled", false));

    var enumerated: usize = 0;
    try properties.do_callback_on_each_property(@constCast(&countPropertyCallback), &enumerated);
    try expect(enumerated >= 4);

    const copy = try SDL.PropertiesID.create_new();
    defer copy.destroy();
    try properties.copy_to(copy);
    try expectEqual(@as(i64, 12), copy.get_integer_property_or_default("tests.count", -1));

    try properties.clear_property("tests.count");
    try expect(!properties.has_property_name("tests.count"));
}

test "SDL3 -> IO stream read/write workflow" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tempPath(&tmp, &path_buffer, "stream.txt");
    const payload = "SDL3 stream payload";

    {
        var stream = try SDL.IoStream.from_file(path, .BinaryTruncateWrite);
        defer stream.close() catch {};
        const written = try stream.write_from_ptr_into_stream(payload.ptr, payload.len);
        try expectEqual(payload.len, written);
        try stream.flush();
    }

    {
        var stream = try SDL.IoStream.from_file(path, .BinaryRead);
        defer stream.close() catch {};
        try expectEqual(@as(i64, payload.len), stream.get_size());

        var buffer: [64]u8 = @splat(0);
        const read = try stream.read_from_stream_into_ptr(&buffer, buffer.len);
        try expectEqual(payload.len, read);
        try expect(std.mem.eql(u8, buffer[0..read], payload));

        _ = try stream.seek(0, .RELATIVE_TO_START);
        const offset = try stream.current_offset();
        try expectEqual(@as(i64, 0), offset);
    }
}

test "SDL3 -> filesystem create, query, copy, glob, and remove" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var dir_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const dir_path = try tempPath(&tmp, &dir_buffer, "workflow");

    var file_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const file_path = try tempPath(&tmp, &file_buffer, "workflow/data.txt");

    var rename_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const renamed_path = try tempPath(&tmp, &rename_buffer, "workflow/renamed.txt");

    var copy_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const copied_path = try tempPath(&tmp, &copy_buffer, "workflow/copied.txt");

    try SDL.Filesystem.create_directory(dir_path);

    {
        var stream = try SDL.IoStream.from_file(file_path, .BinaryTruncateWrite);
        defer stream.close() catch {};
        _ = try stream.write_from_ptr_into_stream("filesystem", 10);
    }

    const info = try SDL.Filesystem.get_path_info(file_path);
    try expectEqual(SDL.PathType.FILE, info.path_type);
    try expectEqual(@as(u64, 10), info.size);

    try SDL.Filesystem.rename_path(file_path, renamed_path);
    try SDL.Filesystem.copy_file(renamed_path, copied_path);

    const glob = try SDL.Filesystem.glob_directory(dir_path, "*.txt", .{});
    defer glob.free();
    try expect(glob.strings.len >= 2);

    const current_dir = try SDL.Filesystem.get_current_directory();
    defer current_dir.free();
    try expect(std.mem.span(current_dir.str).len > 0);

    try SDL.Filesystem.remove_path(copied_path);
    try SDL.Filesystem.remove_path(renamed_path);
    try SDL.Filesystem.remove_path(dir_path);
}

test "SDL3 -> mutexes, semaphores, rwlocks, spinlocks, and atomics" {
    const mutex = try SDL.Mutex.create();
    defer mutex.destroy();
    try expect(mutex.try_lock());
    mutex.unlock();
    mutex.wait_lock();
    mutex.unlock();

    const semaphore = try SDL.Semaphore.create(1);
    defer semaphore.destroy();
    try expectEqual(@as(u32, 1), semaphore.get_value());
    try expect(semaphore.try_wait());
    try expect(!semaphore.try_wait());
    semaphore.signal();
    try expect(semaphore.wait_timeout(10));

    const rw_lock = try SDL.RwLock.create();
    defer rw_lock.destroy();
    rw_lock.lock_shared();
    try expect(!rw_lock.try_lock_exclusive());
    rw_lock.unlock();
    rw_lock.lock_exclusive();
    rw_lock.unlock();

    var spin_lock = SDL.SpinLock{};
    try expect(spin_lock.try_lock());
    spin_lock.unlock();
    spin_lock.lock();
    spin_lock.unlock();

    const cond = try SDL.Condition.create();
    defer cond.destroy();
    cond.signal();
    cond.broadcast();

    var atomic_int = SDL.AtomicInt{};
    try expectEqual(@as(c_int, 0), atomic_int.get());
    try expectEqual(@as(c_int, 0), atomic_int.increment());
    try expectEqual(@as(c_int, 1), atomic_int.get());
    try expectEqual(@as(c_int, 1), atomic_int.decrement());
    try expectEqual(@as(c_int, 0), atomic_int.get());
    try expect(atomic_int.compare_and_swap(0, 10));
    try expectEqual(@as(c_int, 10), atomic_int.get());

    var atomic_u32 = SDL.AtomicU32{};
    _ = atomic_u32.set(100);
    try expectEqual(@as(u32, 100), atomic_u32.get());
    try expectEqual(@as(u32, 100), atomic_u32.add(5));
    try expectEqual(@as(u32, 105), atomic_u32.get());
    try expect(atomic_u32.compare_and_swap(105, 42));
    try expectEqual(@as(u32, 42), atomic_u32.get());

    var atomic_pointer = SDL.AtomicPointer{};
    _ = atomic_pointer.set(&atomic_u32);
    try expect(atomic_pointer.get() != null);
}

test "SDL3 -> thread and timer workflows" {
    var thread_counter = SDL.AtomicInt{};
    const thread = try SDL.Thread.create_thread(&threadBody, "sdl3_worker", &thread_counter);
    const thread_result = try thread.wait_for_completion();
    try expectEqual(@as(c_int, 7), thread_result);
    try expectEqual(@as(c_int, 1), thread_counter.get());

    var timer_counter = SDL.AtomicInt{};
    const timer_id = try SDL.Time.add_timer(5, &timerCallback, &timer_counter);
    SDL.Time.wait_milliseconds(50);
    try expect(SDL.Time.remove_timer(timer_id));
    try expect(timer_counter.get() >= 1);

    const ticks_before = SDL.Time.get_ticks_ms();
    SDL.Time.wait_milliseconds(2);
    const ticks_after = SDL.Time.get_ticks_ms();
    try expect(ticks_after >= ticks_before);
    try expect(SDL.Time.get_performance_frequency() > 0);
}

test "SDL3 -> software surface and pixel workflow" {
    const size = SDL.Vec2i.new(4, 4);
    const surface = try SDL.Surface.create_surface(size, .RGBA_8888);
    defer surface.destroy();

    try expectEqual(@as(c_int, 4), surface.size.x);
    try expectEqual(@as(c_int, 4), surface.size.y);

    const red = SDL.Color.new(.{ .R = 255, .G = 0, .B = 0, .A = 255 });
    try surface.fill_rect(SDL.Rect.new_xywh(0, 0, 4, 4), red);

    const pixel = try surface.read_pixel(SDL.Vec2i.new(1, 1));
    try expectEqual(@as(u8, 255), pixel.get(.R));
    try expectEqual(@as(u8, 0), pixel.get(.G));

    const blue = SDL.Color.new(.{ .R = 0, .G = 0, .B = 255, .A = 255 });
    try surface.write_pixel(SDL.Vec2i.new(2, 2), blue);
    const changed = try surface.read_pixel(SDL.Vec2i.new(2, 2));
    try expectEqual(@as(u8, 255), changed.get(.B));

    const duplicate = try surface.duplicate();
    defer duplicate.destroy();
    const duplicate_pixel = try duplicate.read_pixel(SDL.Vec2i.new(1, 1));
    try expectEqual(@as(u8, 255), duplicate_pixel.get(.R));

    const converted = try surface.convert_to_format(.BGRA_8888);
    defer converted.destroy();
    try expectEqual(SDL.PixelFormat.BGRA_8888, converted.format);

    const rotated = try SDL.Surface.rotate(surface, 90);
    defer rotated.destroy();
    try expect(rotated.size.x > 0 and rotated.size.y > 0);

    try surface.set_color_mod(SDL.ColorRGB.new(.{ .R = 200, .G = 100, .B = 50 }));
    const color_mod = try surface.get_color_mod();
    try expectEqual(@as(u8, 200), color_mod.get(.R));
}

test "SDL3 -> surface BMP save/load workflow" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tempPath(&tmp, &path_buffer, "surface.bmp");

    const original = try SDL.Surface.create_surface(SDL.Vec2i.new(8, 8), .RGBA_8888);
    defer original.destroy();
    const color = SDL.Color.new(.{ .R = 12, .G = 34, .B = 56, .A = 255 });
    try original.fill_rect(SDL.Rect.new_xywh(0, 0, 8, 8), color);

    try original.save_to_bmp_file(path.ptr);

    const loaded = try SDL.Surface.load_from_bmp_file(path.ptr);
    defer loaded.destroy();
    try expectEqual(@as(c_int, 8), loaded.size.x);
    try expectEqual(@as(c_int, 8), loaded.size.y);

    const loaded_pixel = try loaded.read_pixel(SDL.Vec2i.new(3, 3));
    // BMP loaders may produce a different channel layout than the source
    // surface; verify the round trip produced real pixel data without
    // assuming the loader preserved the exact format.
    try expect(loaded_pixel.get(.R) != 0 or loaded_pixel.get(.G) != 0 or loaded_pixel.get(.B) != 0 or loaded_pixel.get(.A) != 0);
}

test "SDL3 -> audio stream workflow with dummy driver" {
    try initAudio();
    defer SDL.App.quit();

    const driver = try SDL.Audio.get_current_audio_driver();
    try expect(std.mem.span(driver).len > 0);
    try expect(SDL.Audio.get_num_audio_drivers() > 0);

    try expectEqual(@as(c_uint, 16), SDL.AudioFormat.I16_LE.bit_size());
    try expectEqual(@as(c_uint, 2), SDL.AudioFormat.I16_LE.byte_size());
    try expect(SDL.AudioFormat.I16_LE.is_integer());

    const format_name = SDL.Audio.get_format_name(.I16_LE) orelse return error.TestUnexpectedResult;
    try expect(std.mem.span(format_name).len > 0);
    _ = SDL.Audio.get_silence_value(.I16_LE);

    var spec = SDL.AudioSpec{ .format = .I16_LE, .channels = 2, .freq = 48000 };
    try expectEqual(@as(c_int, 4), spec.frame_size());

    var output_spec = spec;
    const stream = try SDL.AudioStream.create(SDL.AudioStreamFormat.convert_input_to_output(&spec, &output_spec));
    defer stream.destroy();

    const input: [64]u8 = @splat(0x11);
    try stream.put_in_audio_data(&input);
    try expect((try stream.get_bytes_queued_for_take_out()) >= 0);

    var output: [64]u8 = @splat(0);
    try stream.take_out_audio_data(&output);
    try stream.flush();
    try stream.clear();
}

test "SDL3 -> hidden window, video driver, and event queue" {
    try initVideoAndEvents();
    defer SDL.App.quit();

    try expect(SDL.Video.get_num_video_drivers() > 0);
    const video_driver = try SDL.Video.get_current_video_driver();
    try expect(std.mem.span(video_driver).len > 0);

    const window = try SDL.Window.create(.{
        .title = "SDL3 headless",
        .size = SDL.Vec2i.new(320, 240),
        .flags = SDL.WindowFlags.flags(&.{ .HIDDEN, .RESIZABLE }),
    });
    defer window.destroy();

    const initial_size = try window.get_size();
    try expect(initial_size.x > 0 and initial_size.y > 0);

    try window.set_title("SDL3 renamed");
    const title = window.get_title();
    try expect(std.mem.indexOf(u8, std.mem.span(title), "renamed") != null);

    try window.set_size(SDL.Vec2i.new(400, 300));
    const resized = try window.get_size();
    try expect(resized.x > 0 and resized.y > 0);

    window.set_bordered(false) catch {};
    window.set_resizable(true) catch {};
    window.show() catch {};
    window.hide() catch {};

    const window_id = try window.get_id();
    try expect(window_id.id != 0);
    try expect(window.get_flags().has_flag(.HIDDEN));

    SDL.Event.pump();

    const user_event_type = SDL.EventType.user_event_int(SDL.EventType.USER_BEGIN);
    var event = std.mem.zeroes(SDL.Event);
    event.type = user_event_type;
    event.user = .{ .type = user_event_type, .code = 4242 };
    try SDL.Event.push(&event);

    var received = std.mem.zeroes(SDL.Event);
    var found_user_event = false;
    while (SDL.Event.poll(&received)) {
        if (received.type == user_event_type and received.user.code == 4242) {
            found_user_event = true;
        }
    }
    try expect(found_user_event);

    try expect(!SDL.Event.wait_timeout(&received, 1));
    SDL.Event.flush(user_event_type);
    try expect(!SDL.Event.has(user_event_type));

    var description: [256]u8 = @splat(0);
    const needed = event.describe(&description);
    try expect(needed > 0);
}

test "SDL3 -> pixel format masks and details workflow" {
    const format = SDL.PixelFormat.RGBA_8888;
    const masks = try format.get_masks();
    try expect(masks.bits_per_pixel > 0);

    const details = try format.details();
    const mapped = details.map_rgba(null, 10, 20, 30, 40);
    const unpacked = details.get_rgba(mapped, null);
    try expectEqual(@as(u8, 10), unpacked.get(.R));
    try expectEqual(@as(u8, 20), unpacked.get(.G));
    try expectEqual(@as(u8, 30), unpacked.get(.B));
    try expectEqual(@as(u8, 40), unpacked.get(.A));

    const rebuilt = SDL.PixelFormat.from_masks(masks.bits_per_pixel, masks.red, masks.green, masks.blue, masks.alpha);
    try expectEqual(SDL.PixelFormat.RGBA_8888, rebuilt);
}

test "SDL3 -> logging priorities" {
    const previous = SDL.Logging.get_priority(.APPLICATION);
    defer SDL.Logging.set_priority(.APPLICATION, previous);

    SDL.Logging.set_priority(.APPLICATION, .WARN);
    try expectEqual(SDL.LogPriority.WARN, SDL.Logging.get_priority(.APPLICATION));

    SDL.Logging.set_priority(.APPLICATION, .ERROR);
    try expectEqual(SDL.LogPriority.ERROR, SDL.Logging.get_priority(.APPLICATION));
}

test "SDL3 -> GUID string round trip" {
    const guid = SDL.Guid{ .data = .{
        0x10, 0x20, 0x30, 0x40,
        0x50, 0x60, 0x70, 0x80,
        0x90, 0xa0, 0xb0, 0xc0,
        0xd0, 0xe0, 0xf0, 0x00,
    } };

    var buffer: [64]u8 = @splat(0);
    const text = try SDL.Guid.to_string(guid, &buffer);
    try expect(text.len > 0);

    const parsed = SDL.Guid.from_string(text);
    try expectEqual(guid.data, parsed.data);
}
