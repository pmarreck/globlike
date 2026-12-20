const std = @import("std");
const g = @import("globlike");
const engine = @cImport({
    @cDefine("PCRE2_CODE_UNIT_WIDTH", "8");
    @cInclude("pcre2.h");
});

pub const Options = extern struct { flags: u32, workspace_limit: usize };
pub const Diagnostic = extern struct { kind: u32, engine_code: i32, offset: usize, message: [256]u8 };
pub const Handle = struct { pattern: g.Pattern };

const Status = enum(i32) {
    ok = 0,
    no_match = 1,
    invalid_argument = 2,
    invalid_pattern = 3,
    invalid_utf8 = 4,
    unsupported = 5,
    out_of_memory = 6,
    resource_limit = 7,
    engine_error = 8,
};

fn clear(diagnostic: ?*Diagnostic) void {
    if (diagnostic) |d| d.* = .{ .kind = 0, .engine_code = 0, .offset = std.math.maxInt(usize), .message = @splat(0) };
}

fn report(diagnostic: ?*Diagnostic, status: Status, kind: u32, engine_code: i32, offset: ?usize, message: []const u8) i32 {
    if (diagnostic) |d| {
        d.* = .{ .kind = kind, .engine_code = engine_code, .offset = offset orelse std.math.maxInt(usize), .message = @splat(0) };
        const length = @min(message.len, d.message.len - 1);
        @memcpy(d.message[0..length], message[0..length]);
    }
    return @intFromEnum(status);
}

fn invalidArgument(diagnostic: ?*Diagnostic) i32 {
    return report(diagnostic, .invalid_argument, 256, 0, null, "invalid pointer, length, output handle, or option flags");
}

fn invalidUtf8(diagnostic: ?*Diagnostic) i32 {
    return report(diagnostic, .invalid_utf8, 257, 0, null, "input is not valid UTF-8");
}

fn outOfMemory(diagnostic: ?*Diagnostic) i32 {
    return fromDiagnostic(diagnostic, .{ .kind = .out_of_memory });
}

fn fromDiagnostic(diagnostic: ?*Diagnostic, detail: g.Diagnostic) i32 {
    const status: Status = switch (detail.engine_code) {
        engine.PCRE2_ERROR_HEAP_FAILED, engine.PCRE2_ERROR_NOMEMORY => .out_of_memory,
        engine.PCRE2_ERROR_MATCHLIMIT, engine.PCRE2_ERROR_DEPTHLIMIT, engine.PCRE2_ERROR_HEAPLIMIT => .resource_limit,
        else => switch (detail.kind) {
            .out_of_memory => .out_of_memory,
            .workspace_limit, .extglob_nesting_limit => .resource_limit,
            .invalid_subject => .invalid_utf8,
            .dfa_unsupported, .unsupported_glob_class => .unsupported,
            .match_failed => .engine_error,
            else => .invalid_pattern,
        },
    };
    var buffer: [256]u8 = undefined;
    // C v1 identifiers are independent of the Zig enum's representation.
    const kind: u32 = switch (detail.kind) {
        .unexpected_close => 1,
        .unclosed_excerpt => 2,
        .dangling_escape => 3,
        .regex_syntax => 4,
        .dfa_unsupported => 5,
        .match_failed => 6,
        .out_of_memory => 7,
        .workspace_limit => 8,
        .invalid_subject => 9,
        .unclosed_regex_delimiter => 10,
        .invalid_regex_flag => 11,
        .unsupported_glob_class => 12,
        .unclosed_extglob => 13,
        .extglob_nesting_limit => 14,
    };
    return report(diagnostic, status, kind, detail.engine_code, detail.offset, detail.message(&buffer));
}

// All supplied memory must be valid for its declared length. Null/length
// mismatches and unrepresentable slices are checked before constructing slices.
fn bytes(pointer: ?[*]const u8, length: usize) ?[]const u8 {
    if (length > std.math.maxInt(isize)) return null;
    if (pointer) |p| return p[0..length];
    return if (length == 0) "" else null;
}

fn compileWithAllocator(allocator: std.mem.Allocator, source: ?[*]const u8, length: usize, options: ?*const Options, out: ?*?*Handle, diagnostic: ?*Diagnostic) i32 {
    clear(diagnostic);
    const output = out orelse return invalidArgument(diagnostic);
    output.* = null;
    const input = bytes(source, length) orelse return invalidArgument(diagnostic);
    const opts = if (options) |p| p.* else Options{ .flags = 0, .workspace_limit = 0 };
    if ((opts.flags & ~@as(u32, 1)) != 0) return invalidArgument(diagnostic);
    if (!std.unicode.utf8ValidateSlice(input)) return invalidUtf8(diagnostic);
    var result = g.compile(allocator, input, .{
        .case_insensitive = (opts.flags & 1) != 0,
        .workspace_limit = if (opts.workspace_limit == 0) 262144 else opts.workspace_limit,
    }) catch return outOfMemory(diagnostic);
    if (result == .diagnostic) return fromDiagnostic(diagnostic, result.diagnostic);
    const handle = allocator.create(Handle) catch {
        result.pattern.deinit();
        return outOfMemory(diagnostic);
    };
    handle.* = .{ .pattern = result.pattern };
    output.* = handle;
    return @intFromEnum(Status.ok);
}

export fn globlike_compile_v1(source: ?[*]const u8, length: usize, options: ?*const Options, out: ?*?*Handle, diagnostic: ?*Diagnostic) i32 {
    return compileWithAllocator(std.heap.c_allocator, source, length, options, out, diagnostic);
}

export fn globlike_match_v1(handle: ?*Handle, subject: ?[*]const u8, length: usize, diagnostic: ?*Diagnostic) i32 {
    clear(diagnostic);
    const live = handle orelse return invalidArgument(diagnostic);
    const input = bytes(subject, length) orelse return invalidArgument(diagnostic);
    if (!std.unicode.utf8ValidateSlice(input)) return invalidUtf8(diagnostic);
    return switch (live.pattern.matches(input)) {
        .matched => |matched| @intFromEnum(if (matched) Status.ok else Status.no_match),
        .diagnostic => |detail| fromDiagnostic(diagnostic, detail),
    };
}

export fn globlike_free_v1(handle: ?*Handle) void {
    if (handle) |live| {
        const allocator = live.pattern.allocator;
        live.pattern.deinit();
        allocator.destroy(live);
    }
}

fn allocationCase(allocator: std.mem.Allocator, source: []const u8) !void {
    var handle: ?*Handle = null;
    var diagnostic: Diagnostic = undefined;
    const status = compileWithAllocator(allocator, source.ptr, source.len, null, &handle, &diagnostic);
    defer globlike_free_v1(handle);
    if (status == @intFromEnum(Status.out_of_memory)) {
        try std.testing.expect(handle == null);
        try std.testing.expectEqual(@as(u32, 7), diagnostic.kind);
        return error.OutOfMemory;
    }
    if (status == @intFromEnum(Status.ok)) {
        try std.testing.expect(handle != null);
    } else {
        try std.testing.expectEqual(@intFromEnum(Status.invalid_pattern), status);
        try std.testing.expect(handle == null);
    }
}

test "C handle construction and errors release every Zig allocation" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, allocationCase, .{"**/@(*.jpg|%r{[0-9]+}.png)"});
    try std.testing.checkAllAllocationFailures(std.testing.allocator, allocationCase, .{"%r{"});
}

test "C status preserves engine allocation and resource errors" {
    var diagnostic: Diagnostic = undefined;
    try std.testing.expectEqual(@intFromEnum(Status.out_of_memory), fromDiagnostic(&diagnostic, .{ .kind = .regex_syntax, .engine_code = engine.PCRE2_ERROR_HEAP_FAILED }));
    try std.testing.expectEqual(@intFromEnum(Status.resource_limit), fromDiagnostic(&diagnostic, .{ .kind = .match_failed, .engine_code = engine.PCRE2_ERROR_MATCHLIMIT }));
    try std.testing.expectEqual(@intFromEnum(Status.engine_error), fromDiagnostic(&diagnostic, .{ .kind = .match_failed }));
}
