const std = @import("std");
const g = @import("globlike");

var input: [16384]u8 = undefined;
var output: [512]u8 = undefined;

export fn buffer() [*]u8 {
    return &input;
}

export fn results() [*]u8 {
    return &output;
}

fn problem(d: g.Diagnostic) usize {
    var scratch: [256]u8 = undefined;
    const message = d.message(&scratch);
    const text = if (d.offset) |at|
        std.fmt.bufPrint(&output, "{s} at byte {d}", .{ message, at }) catch return 0
    else
        std.fmt.bufPrint(&output, "{s}", .{message}) catch return 0;
    return text.len;
}

// The worker creates a fresh instance for each UTF-8 batch. Zero means
// success with one byte per path. Positive values are error message lengths.
export fn classify(length: usize, fold: bool) usize {
    if (length > input.len) return problem(.{ .kind = .workspace_limit });
    var rows = std.mem.splitScalar(u8, input[0..length], '\n');
    var compiled = g.compile(std.heap.c_allocator, rows.next().?, .{ .case_insensitive = fold }) catch return problem(.{ .kind = .out_of_memory });
    if (compiled == .diagnostic) return problem(compiled.diagnostic);
    defer compiled.pattern.deinit();
    var i: usize = 0;
    while (rows.next()) |path| : (i += 1) {
        if (i >= output.len) return problem(.{ .kind = .workspace_limit });
        switch (compiled.pattern.matches(path)) {
            .matched => |yes| output[i] = @intFromBool(yes),
            .diagnostic => |d| return problem(d),
        }
    }
    return 0;
}
