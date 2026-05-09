const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Create root module
    const root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    // Link libc and giflib to root module (MacPorts paths)
    root_module.linkSystemLibrary("c", .{});
    root_module.addSystemIncludePath(.{ .cwd_relative = "/opt/local/include" });
    root_module.addLibraryPath(.{ .cwd_relative = "/opt/local/lib" });
    root_module.linkSystemLibrary("gif", .{});

    // Main executable
    const exe = b.addExecutable(.{
        .name = "gif-lzw-simplify",
        .root_module = root_module,
    });

    b.installArtifact(exe);

    // Test suite
    const test_module = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    });

    test_module.linkSystemLibrary("c", .{});
    test_module.addSystemIncludePath(.{ .cwd_relative = "/opt/local/include" });
    test_module.addLibraryPath(.{ .cwd_relative = "/opt/local/lib" });
    test_module.linkSystemLibrary("gif", .{});

    const test_exe = b.addTest(.{
        .name = "tests",
        .root_module = test_module,
    });

    const run_test = b.addRunArtifact(test_exe);
    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_test.step);

    // Run executable
    const run_cmd = b.addRunArtifact(exe);
    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    const run_step = b.step("run", "Run the simplifier");
    run_step.dependOn(&run_cmd.step);
}
