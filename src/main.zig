const std = @import("std");
const gif_io = @import("gif_io.zig");
const gif_writer = @import("gif_writer.zig");
const lzw = @import("lzw.zig");
const globals = @import("globals.zig");
const c = globals.c;

const Config = struct {
    input_path: []const u8,
    output_path: []const u8,
    clear_interval: usize = 64,
    verbose: bool = false,
};

pub export fn main(argc: c_int, argv: [*][*:0]u8) c_int {
    return mainImpl(argc, argv) catch |err| {
        std.debug.print("Error: {}\n", .{err});
        return 1;
    };
}

fn mainImpl(argc: c_int, argv: [*][*:0]u8) !c_int {
    const allocator = globals.allocator;

    const argc_usize = @as(usize, @intCast(argc));

    if (argc_usize < 3) {
        std.debug.print("Usage: gif-lzw-simplify <input.gif> <output.gif> [--clear-interval N] [--verbose]\n", .{});
        return 0;
    }

    var config = Config{
        .input_path = std.mem.span(argv[1]),
        .output_path = std.mem.span(argv[2]),
    };

    var i: usize = 3;
    while (i < argc_usize) : (i += 1) {
        const arg = std.mem.span(argv[i]);
        if (std.mem.eql(u8, arg, "--clear-interval")) {
            if (i + 1 < argc_usize) {
                i += 1;
                const value = std.mem.span(argv[i]);
                config.clear_interval = try std.fmt.parseInt(usize, value, 10);
            }
        } else if (std.mem.eql(u8, arg, "--verbose")) {
            config.verbose = true;
        }
    }

    if (config.verbose) {
        std.debug.print("GIF LZW Simplifier\n", .{});
        std.debug.print("Reading: {s}\n", .{config.input_path});
    }

    const input_path_cstr = try allocator.dupeZ(u8, config.input_path);
    defer allocator.free(input_path_cstr);

    const output_path_cstr = try allocator.dupeZ(u8, config.output_path);
    defer allocator.free(output_path_cstr);

    // Step 1: Read input GIF to extract decompressed pixel data
    var gif_data = try gif_io.readGif(allocator, config.input_path);
    defer gif_data.deinit();

    if (config.verbose) {
        std.debug.print("  Dimensions: {}x{}\n", .{ gif_data.width, gif_data.height });
        std.debug.print("  Frames: {}\n", .{gif_data.frame_count});
        std.debug.print("  Clear interval: {}\n", .{config.clear_interval});
    }

    // Step 2: Compress each frame with anti-LZW
    var lzw_frames = try allocator.alloc([]u8, gif_data.frame_count);
    defer {
        for (lzw_frames) |frame_data| {
            allocator.free(frame_data);
        }
        allocator.free(lzw_frames);
    }

    // Determine palette size from first frame (simplified: assume all frames use same palette size)
    // In a real implementation, we'd query giflib for the actual palette size per frame
    const palette_size = 256; // Conservative default; GIF decoders should handle this

    for (0..gif_data.frame_count) |frame_idx| {
        const frame = gif_data.frames[frame_idx];

        var encoder = try lzw.LzwEncoder.init(allocator, palette_size, config.clear_interval);
        defer encoder.deinit();

        // Encode all pixels in frame
        for (frame.pixel_data) |pixel| {
            try encoder.encodePixel(pixel);
        }

        // Finalize and copy encoded data
        const encoded = try encoder.finalize();
        lzw_frames[frame_idx] = try allocator.dupe(u8, encoded);

        if (config.verbose) {
            std.debug.print("  Frame {}: {} bytes encoded\n", .{ frame_idx, encoded.len });
        }
    }

    // Step 3: Transform GIF by copying structure and replacing image data
    if (config.verbose) {
        std.debug.print("Writing: {s}\n", .{config.output_path});
    }

    // Open input file for reading (fresh file handle)
    const input_file = c.fopen(input_path_cstr, "rb") orelse {
        std.debug.print("Error: Could not open input file\n", .{});
        return 1;
    };
    defer _ = c.fclose(input_file);

    const output_file = c.fopen(output_path_cstr, "wb") orelse {
        std.debug.print("Error: Could not open output file\n", .{});
        return 1;
    };
    defer _ = c.fclose(output_file);

    var writer = gif_writer.GifBinaryWriter.init(input_file, output_file, gif_data.frame_count, allocator);
    try writer.transformGif(lzw_frames);

    if (config.verbose) {
        std.debug.print("Done!\n", .{});
    }

    return 0;
}
