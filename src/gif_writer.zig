const std = @import("std");
const globals = @import("globals.zig");
const c = globals.c;

pub const GifBinaryWriter = struct {
    input_file: *c.FILE,
    output_file: *c.FILE,
    frame_count: usize,
    allocator: std.mem.Allocator,

    pub fn init(
        input_file: *c.FILE,
        output_file: *c.FILE,
        frame_count: usize,
        allocator: std.mem.Allocator,
    ) GifBinaryWriter {
        return GifBinaryWriter{
            .input_file = input_file,
            .output_file = output_file,
            .frame_count = frame_count,
            .allocator = allocator,
        };
    }

    fn writeBytes(self: GifBinaryWriter, data: []const u8) !void {
        const written = c.fwrite(data.ptr, 1, data.len, self.output_file);
        if (written != data.len) {
            return error.WriteError;
        }
    }

    fn copyUntil(self: GifBinaryWriter, marker: u8) !void {
        var byte_buf: [1]u8 = undefined;
        while (c.fread(&byte_buf, 1, 1, self.input_file) == 1) {
            try self.writeBytes(&byte_buf);
            if (byte_buf[0] == marker) {
                break;
            }
        }
    }

    fn copyBytes(self: GifBinaryWriter, count: usize) !void {
        if (count == 0) return;
        const buffer = try self.allocator.alloc(u8, count);
        defer self.allocator.free(buffer);
        if (c.fread(buffer.ptr, 1, count, self.input_file) != count) {
            return error.ReadError;
        }
        try self.writeBytes(buffer);
    }

    fn skipBytes(self: GifBinaryWriter, count: usize) !void {
        if (count == 0) return;
        const buffer = try self.allocator.alloc(u8, count);
        defer self.allocator.free(buffer);
        if (c.fread(buffer.ptr, 1, count, self.input_file) != count) {
            return error.ReadError;
        }
    }

    fn skipDataBlocks(self: GifBinaryWriter) !void {
        var size_buf: [1]u8 = undefined;
        while (true) {
            if (c.fread(&size_buf, 1, 1, self.input_file) != 1) {
                return error.ReadError;
            }
            if (size_buf[0] == 0) {
                break;
            }
            try self.skipBytes(size_buf[0]);
        }
    }

    fn writeDataBlocks(self: GifBinaryWriter, data: []const u8) !void {
        var offset: usize = 0;
        while (offset < data.len) {
            const block_len = @min(255, data.len - offset);
            var block_header: [1]u8 = .{@as(u8, @intCast(block_len))};
            try self.writeBytes(&block_header);
            try self.writeBytes(data[offset .. offset + block_len]);
            offset += block_len;
        }
        // Block terminator
        var terminator: [1]u8 = .{0};
        try self.writeBytes(&terminator);
    }

    /// Copy GIF with replaced LZW data
    pub fn transformGif(self: GifBinaryWriter, lzw_data: []const []const u8) !void {
        var frame_idx: usize = 0;
        var byte_buf: [1]u8 = undefined;

        // Copy and parse header and logical screen descriptor
        var header_lsd: [13]u8 = undefined;
        if (c.fread(&header_lsd, 1, 13, self.input_file) != 13) {
            return error.ReadError;
        }
        try self.writeBytes(&header_lsd);

        // Check if global color table is present (bit 7 of packed byte at offset 10)
        if ((header_lsd[10] & 0x80) != 0) {
            const gct_bits = (header_lsd[10] & 0x07);
            const gct_size: usize = @as(usize, 1) << @as(u6, @intCast(gct_bits + 1));
            try self.copyBytes(gct_size * 3);
        }

        // Process data blocks and images
        while (c.fread(&byte_buf, 1, 1, self.input_file) == 1) {
            const byte_val = byte_buf[0];

            if (byte_val == 0x21) {
                // Extension - copy it all
                try self.writeBytes(&byte_buf);
                var ext_label: [1]u8 = undefined;
                if (c.fread(&ext_label, 1, 1, self.input_file) != 1) {
                    return error.ReadError;
                }
                try self.writeBytes(&ext_label);

                // Copy all extension data blocks
                var size_buf: [1]u8 = undefined;
                while (true) {
                    if (c.fread(&size_buf, 1, 1, self.input_file) != 1) {
                        return error.ReadError;
                    }
                    try self.writeBytes(&size_buf);
                    if (size_buf[0] == 0) break;
                    try self.copyBytes(size_buf[0]);
                }
            } else if (byte_val == 0x2C) {
                // Image separator
                try self.writeBytes(&byte_buf);

                // Copy image descriptor (8 bytes: left, top, width, height)
                var image_desc: [8]u8 = undefined;
                if (c.fread(&image_desc, 1, 8, self.input_file) != 8) {
                    return error.ReadError;
                }
                try self.writeBytes(&image_desc);

                // Read packed byte (comes AFTER the descriptor)
                var packed_byte: [1]u8 = undefined;
                if (c.fread(&packed_byte, 1, 1, self.input_file) != 1) {
                    return error.ReadError;
                }
                try self.writeBytes(&packed_byte);

                // Check for local color table
                if ((packed_byte[0] & 0x80) != 0) {
                    const lct_bits = (packed_byte[0] & 0x07);
                    const lct_size: usize = @as(usize, 1) << @as(u6, @intCast(lct_bits + 1));
                    try self.copyBytes(lct_size * 3);
                }

                // Read original LZW code size
                var lzw_code_size: [1]u8 = undefined;
                if (c.fread(&lzw_code_size, 1, 1, self.input_file) != 1) {
                    return error.ReadError;
                }

                // Skip original LZW data blocks
                try self.skipDataBlocks();

                // Write new LZW data
                if (frame_idx < lzw_data.len) {
                    try self.writeBytes(&lzw_code_size);
                    try self.writeDataBlocks(lzw_data[frame_idx]);
                }

                frame_idx += 1;
            } else if (byte_val == 0x3B) {
                // Trailer
                try self.writeBytes(&byte_buf);
                break;
            }
        }
    }
};
