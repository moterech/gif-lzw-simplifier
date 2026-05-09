const std = @import("std");
const bitstream = @import("bitstream.zig");
const Allocator = std.mem.Allocator;

pub const LzwEncoder = struct {
    bitstream: bitstream.BitStream,
    palette_size: usize,
    min_code_size: u5,
    clear_code: u16,
    eoi_code: u16,
    current_code_size: u5,
    clear_interval: usize,
    pixel_count: usize,
    allocator: Allocator,

    pub fn init(
        allocator: Allocator,
        palette_size: usize,
        clear_interval: usize,
    ) !LzwEncoder {
        // GIF spec: LZW minimum code size is ceil(log2(palette_size + 2))
        // palette_size colors + CLEAR code + EOI code
        // GIF standard requires minimum of 2 bits, but many decoders expect at least 3
        const codes_needed = palette_size + 2;
        const raw_mcs: u5 = if (codes_needed <= 2)
            2
        else if (codes_needed <= 4)
            2
        else
            @as(u5, @intCast(@min(12, std.math.log2_int(u32, @as(u32, @intCast(codes_needed - 1))) + 1)));

        const min_code_size: u5 = @max(raw_mcs, 2);

        const clear_code: u16 = @as(u16, @intCast(palette_size));
        const eoi_code: u16 = clear_code + 1;

        return LzwEncoder{
            .bitstream = try bitstream.BitStream.init(allocator, 4096),
            .palette_size = palette_size,
            .min_code_size = min_code_size,
            .clear_code = clear_code,
            .eoi_code = eoi_code,
            .current_code_size = min_code_size,
            .clear_interval = clear_interval,
            .pixel_count = 0,
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *LzwEncoder) void {
        self.bitstream.deinit();
    }

    pub fn encodePixel(self: *LzwEncoder, pixel: u8) !void {
        // Insert clear code at intervals (but not at start - standard GIF starts with pixel data)
        if (self.pixel_count > 0 and self.pixel_count % self.clear_interval == 0) {
            try self.bitstream.writeBits(@as(u32, self.clear_code), self.current_code_size);
            self.current_code_size = self.min_code_size;
        }

        // Emit pixel value as code
        try self.bitstream.writeBits(@as(u32, pixel), self.current_code_size);

        // Simplified LZW: code size never grows because we don't learn dictionary entries
        // (we only emit pixel codes, CLEAR, and EOI)

        self.pixel_count += 1;
    }

    pub fn finalize(self: *LzwEncoder) ![]u8 {
        // Emit EOI code
        try self.bitstream.writeBits(@as(u32, self.eoi_code), self.current_code_size);

        return self.bitstream.getBytes();
    }
};

test "lzw: init with palette_size 256" {
    var encoder = try LzwEncoder.init(std.testing.allocator, 256, 64);
    defer encoder.deinit();

    // Need 258 codes (0-255 pixels, 256 CLEAR, 257 EOI) -> 9 bits
    try std.testing.expectEqual(@as(u5, 9), encoder.min_code_size);
    try std.testing.expectEqual(@as(u16, 256), encoder.clear_code);
    try std.testing.expectEqual(@as(u16, 257), encoder.eoi_code);
}

test "lzw: init with palette_size 16" {
    var encoder = try LzwEncoder.init(std.testing.allocator, 16, 64);
    defer encoder.deinit();

    // Need 18 codes (0-15 pixels, 16 CLEAR, 17 EOI) -> 5 bits
    try std.testing.expectEqual(@as(u5, 5), encoder.min_code_size);
    try std.testing.expectEqual(@as(u16, 16), encoder.clear_code);
    try std.testing.expectEqual(@as(u16, 17), encoder.eoi_code);
}

test "lzw: init with palette_size 2" {
    var encoder = try LzwEncoder.init(std.testing.allocator, 2, 64);
    defer encoder.deinit();

    // Need 4 codes (0-1 pixels, 2 CLEAR, 3 EOI) -> 2 bits
    try std.testing.expectEqual(@as(u5, 2), encoder.min_code_size);
    try std.testing.expectEqual(@as(u16, 2), encoder.clear_code);
    try std.testing.expectEqual(@as(u16, 3), encoder.eoi_code);
}

test "lzw: encode pixels and clear" {
    var encoder = try LzwEncoder.init(std.testing.allocator, 256, 64);
    defer encoder.deinit();

    // Encode 70 pixels (clear should happen at 0 and 64)
    for (0..70) |i| {
        try encoder.encodePixel(@as(u8, @intCast(i % 256)));
    }

    const data = try encoder.finalize();
    // Should have encoded data without errors
    try std.testing.expect(data.len > 0);
}
