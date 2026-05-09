// Test root module - references all test modules without the main function
const std = @import("std");

test "ref all decls" {
    _ = @import("bitstream.zig");
    _ = @import("lzw.zig");
}
