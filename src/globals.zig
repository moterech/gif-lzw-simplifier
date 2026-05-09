pub const std = @import("std");

// Standard C library bindings (FILE, fopen, fclose, fwrite, etc.)
pub const c = @cImport({
    @cInclude("stdio.h");
});

// giflib C bindings
pub const gif = @cImport({
    @cDefine("_DEFAULT_SOURCE", "1");
    @cInclude("gif_lib.h");
});

// Re-export common giflib types
pub const GifFile = gif.GifFileType;
pub const SavedImage = gif.SavedImage;
pub const GraphicsControlBlock = gif.GraphicsControlBlock;
pub const GifColorType = gif.GifColorType;

// Global allocator - using page allocator
pub const allocator = std.heap.page_allocator;

pub fn deinitAllocator() void {
    // Page allocator doesn't need deinitialization
}
