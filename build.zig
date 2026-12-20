const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.OptimizeMode, "optimize", "Optimization mode (default: ReleaseFast)") orelse .ReleaseFast;
    const lib = b.addModule("globlike", .{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
    });
    const pcre = b.dependency("pcre2", .{ .target = target, .optimize = optimize, .linkage = .static, .@"code-unit-width" = .@"8" }).artifact("pcre2-8");
    lib.linkLibrary(pcre);
    lib.addIncludePath(pcre.getEmittedIncludeTree());
    lib.link_libc = true;
    if (b.option(bool, "demo", "Build the browser matcher") orelse false) {
        const demo = b.addExecutable(.{ .name = "matcher", .root_module = b.createModule(.{
            .root_source_file = b.path("src/demo.zig"),
            .target = target,
            .optimize = optimize,
            .strip = true,
            .imports = &.{.{ .name = "globlike", .module = lib }},
        }) });
        demo.entry = .disabled;
        demo.rdynamic = true;
        demo.stack_size = 1024 * 1024;
        demo.max_memory = 16 * 1024 * 1024;
        b.installArtifact(demo);
        return;
    }
    const abi = b.createModule(.{
        .root_source_file = b.path("src/c_api.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "globlike", .module = lib }},
        .link_libc = true,
    });
    const archive = b.addLibrary(.{ .name = "globlike", .linkage = .static, .root_module = abi });
    abi.addIncludePath(pcre.getEmittedIncludeTree());
    archive.link_function_sections = true;
    archive.link_data_sections = true;
    b.installArtifact(archive);
    b.installFile("include/globlike.h", "include/globlike.h");
    b.installFile("examples/match.c", "share/doc/globlike/examples/match.c");
    // Expose the transitive archive for consumers that bundle static archives.
    b.installArtifact(pcre);
    b.installFile("LICENSE", "share/licenses/globlike/LICENSE");
    b.installFile("PCRE2-LICENSE.md", "share/licenses/globlike/PCRE2-LICENSE.md");
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tests/unit/all.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "globlike", .module = lib }},
    }) });
    const test_step = b.step("test", "Run all tests");
    const check_step = b.step("check", "Compile all tests without executing them");
    test_step.dependOn(&b.addRunArtifact(tests).step);
    check_step.dependOn(&tests.step);
    const abi_tests = b.addTest(.{ .root_module = abi });
    test_step.dependOn(&b.addRunArtifact(abi_tests).step);
    check_step.dependOn(&abi_tests.step);
}
