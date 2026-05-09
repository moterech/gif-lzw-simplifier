const std = @import("std");
const globals = @import("globals.zig");

pub const FrameData = struct {
    pixel_data: []u8,
    width: u16,
    height: u16,
    allocator: std.mem.Allocator,

    pub fn deinit(self: *FrameData) void {
        self.allocator.free(self.pixel_data);
    }
};

pub const GifData = struct {
    width: u16,
    height: u16,
    frame_count: usize,
    frames: []FrameData,
    allocator: std.mem.Allocator,

    pub fn deinit(self: *GifData) void {
        for (self.frames) |*frame| {
            frame.deinit();
        }
        self.allocator.free(self.frames);
    }
};

pub fn readGif(allocator: std.mem.Allocator, file_path: []const u8) !GifData {
    const gif_file = globals.gif.DGifOpenFileName(
        @as([*c]const u8, @ptrCast(file_path)),
    );

    if (gif_file == null) {
        std.debug.print("Error opening GIF\n", .{});
        return error.GifOpenFailed;
    }

    defer {
        _ = globals.gif.DGifCloseFile(gif_file);
    }

    if (globals.gif.DGifSlurp(gif_file) == globals.gif.GIF_ERROR) {
        std.debug.print("Error reading GIF\n", .{});
        return error.GifReadFailed;
    }

    const width = gif_file.*.SWidth;
    const height = gif_file.*.SHeight;
    const frame_count = gif_file.*.ImageCount;

    // Extract decompressed pixel data for each frame
    var frames = try allocator.alloc(FrameData, @as(usize, @intCast(frame_count)));
    errdefer allocator.free(frames);

    for (0..@as(usize, @intCast(frame_count))) |i| {
        const saved_image = gif_file.*.SavedImages[i];

        const frame_width = saved_image.ImageDesc.Width;
        const frame_height = saved_image.ImageDesc.Height;

        // Extract pixel data (decompressed by DGifSlurp)
        const pixel_count: usize = @as(usize, @intCast(frame_width)) * @as(usize, @intCast(frame_height));
        const pixel_data = try allocator.alloc(u8, pixel_count);
        @memcpy(pixel_data, saved_image.RasterBits[0..pixel_count]);

        frames[i] = FrameData{
            .pixel_data = pixel_data,
            .width = @as(u16, @intCast(frame_width)),
            .height = @as(u16, @intCast(frame_height)),
            .allocator = allocator,
        };
    }

    return GifData{
        .width = @as(u16, @intCast(width)),
        .height = @as(u16, @intCast(height)),
        .frame_count = @as(usize, @intCast(frame_count)),
        .frames = frames,
        .allocator = allocator,
    };
}
