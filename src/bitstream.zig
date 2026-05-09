const std = @import("std");
const Allocator = std.mem.Allocator;

pub const BitStream = struct {
    data: []u8,
    bit_pos: usize = 0,
    capacity: usize,
    allocator: Allocator,

    pub fn init(allocator: Allocator, initial_capacity: usize) !BitStream {
        const data = try allocator.alloc(u8, initial_capacity);
        @memset(data, 0);
        return BitStream{
            .data = data,
            .capacity = initial_capacity,
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *BitStream) void {
        self.allocator.free(self.data);
    }

    pub fn writeBits(self: *BitStream, value: u32, num_bits: u5) !void {
        var bits_written: u5 = 0;

        while (bits_written < num_bits) {
            // Ensure we have capacity
            const byte_idx = self.bit_pos / 8;
            if (byte_idx >= self.capacity) {
                // Grow capacity
                const new_capacity = self.capacity * 2;
                self.data = try self.allocator.realloc(self.data, new_capacity);
                @memset(self.data[self.capacity..new_capacity], 0);
                self.capacity = new_capacity;
            }

            const bit_in_byte: u5 = @as(u5, @intCast(self.bit_pos % 8));
            const bits_to_write: u5 = @min(8 - bit_in_byte, num_bits - bits_written);

            // Extract bits from value (LSB-first)
            const bits = (value >> bits_written) & (((@as(u32, 1) << bits_to_write) - 1));

            // Write bits to current byte (LSB-first within byte)
            self.data[byte_idx] |= @as(u8, @intCast(bits << bit_in_byte));

            self.bit_pos += bits_to_write;
            bits_written += bits_to_write;
        }
    }

    pub fn byteLength(self: BitStream) usize {
        return (self.bit_pos + 7) / 8;
    }

    pub fn getBytes(self: BitStream) []u8 {
        return self.data[0..self.byteLength()];
    }

    pub fn clear(self: *BitStream) void {
        @memset(self.data, 0);
        self.bit_pos = 0;
    }
};

// Tests
test "bitstream: write single byte" {
    var bs = try BitStream.init(std.testing.allocator, 16);
    defer bs.deinit();

    try bs.writeBits(0xFF, 8);
    const bytes = bs.getBytes();

    try std.testing.expectEqual(@as(usize, 1), bytes.len);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[0]);
}

test "bitstream: write 9-bit code across byte boundary" {
    var bs = try BitStream.init(std.testing.allocator, 16);
    defer bs.deinit();

    // Write 0x1FF (9 bits: 111111111) LSB-first
    // Byte 0 should get bits 0-7: 11111111 = 0xFF
    // Byte 1 should get bit 8: 1 = 0x01
    try bs.writeBits(0x1FF, 9);
    const bytes = bs.getBytes();

    try std.testing.expectEqual(@as(usize, 2), bytes.len);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[0]);
    try std.testing.expectEqual(@as(u8, 0x01), bytes[1]);
}

test "bitstream: multiple codes with size growth" {
    var bs = try BitStream.init(std.testing.allocator, 32);
    defer bs.deinit();

    // Write sequence of codes: 0x00 (8 bits), 0x01 (8 bits), 0x1FF (9 bits) = 25 bits = 4 bytes
    try bs.writeBits(0x00, 8);
    try bs.writeBits(0x01, 8);
    try bs.writeBits(0x1FF, 9);

    const bytes = bs.getBytes();
    try std.testing.expectEqual(@as(usize, 4), bytes.len);
    try std.testing.expectEqual(@as(u8, 0x00), bytes[0]);
    try std.testing.expectEqual(@as(u8, 0x01), bytes[1]);
    try std.testing.expectEqual(@as(u8, 0xFF), bytes[2]);
    try std.testing.expectEqual(@as(u8, 0x01), bytes[3]);
}
