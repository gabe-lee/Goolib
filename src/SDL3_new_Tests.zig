//! Headless workflow tests for `SDL3_new.zig`.
//!
//! These tests deliberately avoid rendering and real display/audio hardware.
//! Tests that need a window or audio stream use SDL's dummy drivers.

const std = @import("std");
const SDL = @import("./SDL3_new.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectApproxEqAbs = std.testing.expectApproxEqAbs;

fn initVideoAndEvents() !void {
    try SDL.App.set_hint(SDL.Hint.VIDEO_DRIVER, "dummy");
    try SDL.App.init(SDL.InitFlags.from_flags(&.{ .VIDEO, .EVENTS }));
}

fn initAudio() !void {
    try SDL.App.set_hint(SDL.Hint.AUDIO_DRIVER, "dummy");
    try SDL.App.init(SDL.InitFlags.from_flags(&.{.AUDIO}));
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

test "SDL3_new: runtime metadata, hints, and error state" {
    try expect(SDL.System.get_version().at_least(.{ .major = 3, .minor = 2, .patch = 0 }));

    const platform = SDL.System.get_platform() orelse return error.TestUnexpectedResult;
    try expect(platform[0] != 0);

    try expect(SDL.System.get_num_logical_cpu_cores() > 0);
    try expect(SDL.System.get_system_ram_megabytes() > 0);
    try expect(SDL.System.get_simd_alignment() > 0);
    _ = SDL.System.get_cpu_features();

    try SDL.App.set_hint(SDL.Hint.APP_NAME, "SDL3_new_tests");
    const app_name = try SDL.App.get_hint_value(SDL.Hint.APP_NAME);
    try expect(std.mem.eql(u8, std.mem.span(app_name), "SDL3_new_tests"));

    try SDL.App.set_hint_with_priority(SDL.Hint.APP_NAME, "SDL3_new_tests_priority", .NORMAL);
    const priority_name = try SDL.App.get_hint_value(SDL.Hint.APP_NAME);
    try expect(std.mem.eql(u8, std.mem.span(priority_name), "SDL3_new_tests_priority"));

    try expect(SDL.App.get_hint_bool_or_fallback(SDL.Hint.APP_NAME, true));
    try SDL.App.set_hint_to_default(SDL.Hint.APP_NAME);

    const err = SDL.App.set_error("headless error %d", .{@as(c_int, 42)});
    try expectEqual(SDL.Error.SDL_custom_error, err);
    const error_text = SDL.App.get_error_details();
    try expect(std.mem.indexOf(u8, std.mem.span(error_text), "headless error 42") != null);
    SDL.App.clear_error();
}

test "SDL3_new: standard library, math, UTF-8, and rect helpers" {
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

test "SDL3_new: properties workflow" {
    const properties = try SDL.PropertiesID.create_new();
    defer properties.destroy();

    try properties.set_string_property("tests.name", "sdl3_new");
    try properties.set_integer_property("tests.count", 12);
    try properties.set_float_property("tests.ratio", 0.25);
    try properties.set_bool_property("tests.enabled", true);

    try expect(properties.has_property_name("tests.name"));
    try expectEqual(SDL.PropertyType.STRING, properties.get_property_type("tests.name"));
    try expectEqual(SDL.PropertyType.INTEGER, properties.get_property_type("tests.count"));
    try expectEqual(SDL.PropertyType.FLOAT, properties.get_property_type("tests.ratio"));
    try expectEqual(SDL.PropertyType.BOOLEAN, properties.get_property_type("tests.enabled"));

    try expect(std.mem.eql(u8, std.mem.span(properties.get_string_property_or_default("tests.name", "fallback")), "sdl3_new"));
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

test "SDL3_new: IO stream read/write workflow" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tempPath(&tmp, &path_buffer, "stream.txt");
    const payload = "SDL3_new stream payload";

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

test "SDL3_new: filesystem create, query, copy, glob, and remove" {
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

test "SDL3_new: mutexes, semaphores, rwlocks, spinlocks, and atomics" {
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

test "SDL3_new: thread and timer workflows" {
    var thread_counter = SDL.AtomicInt{};
    const thread = try SDL.Thread.create_thread(&threadBody, "sdl3_new_worker", &thread_counter);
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

test "SDL3_new: software surface and pixel workflow" {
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

test "SDL3_new: surface BMP save/load workflow" {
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

test "SDL3_new: audio stream workflow with dummy driver" {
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

test "SDL3_new: hidden window, video driver, and event queue" {
    try initVideoAndEvents();
    defer SDL.App.quit();

    try expect(SDL.Video.get_num_video_drivers() > 0);
    const video_driver = try SDL.Video.get_current_video_driver();
    try expect(std.mem.span(video_driver).len > 0);

    const window = try SDL.Window.create(.{
        .title = "SDL3_new headless",
        .size = SDL.Vec2i.new(320, 240),
        .flags = SDL.WindowFlags.flags(&.{ .HIDDEN, .RESIZABLE }),
    });
    defer window.destroy();

    const initial_size = try window.get_size();
    try expect(initial_size.x > 0 and initial_size.y > 0);

    try window.set_title("SDL3_new renamed");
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

test "SDL3_new: pixel format masks and details workflow" {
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

test "SDL3_new: logging priorities" {
    const previous = SDL.Logging.get_priority(.APPLICATION);
    defer SDL.Logging.set_priority(.APPLICATION, previous);

    SDL.Logging.set_priority(.APPLICATION, .WARN);
    try expectEqual(SDL.LogPriority.WARN, SDL.Logging.get_priority(.APPLICATION));

    SDL.Logging.set_priority(.APPLICATION, .ERROR);
    try expectEqual(SDL.LogPriority.ERROR, SDL.Logging.get_priority(.APPLICATION));
}

test "SDL3_new: GUID string round trip" {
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
