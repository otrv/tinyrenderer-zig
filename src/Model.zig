const std = @import("std");

const Self = @This();

vertices: std.ArrayList([3]f32),
faces: std.ArrayList([3]i32),
allocator: std.mem.Allocator,

pub fn init(allocator: std.mem.Allocator) !Self {
    return .{
        .vertices = try std.ArrayList([3]f32).initCapacity(allocator, 10),
        .faces = try std.ArrayList([3]i32).initCapacity(allocator, 10),
        .allocator = allocator,
    };
}

pub fn loadObj(self: *Self, io: std.Io, filename: []const u8) !void {
    const file = try std.Io.Dir.cwd().openFile(io, filename, .{});
    defer file.close(io);

    var read_buffer: [1024]u8 = undefined;
    var file_reader = file.reader(io, &read_buffer);

    const reader = &file_reader.interface;

    while (try reader.takeDelimiter('\n')) |line| {
        var line_it = std.mem.tokenizeScalar(u8, line, ' ');
        var line_idx: usize = 0;
        var tokens: [4][]const u8 = undefined;
        while (line_it.next()) |section| : (line_idx += 1) {
            tokens[line_idx] = section;
        }

        if (std.mem.eql(u8, tokens[0], "v")) {
            const x = try std.fmt.parseFloat(f32, tokens[1]);
            const y = try std.fmt.parseFloat(f32, tokens[2]);
            const z = try std.fmt.parseFloat(f32, tokens[3]);

            try self.vertices.append(self.allocator, .{ x, y, z });
        } else if (std.mem.eql(u8, tokens[0], "f")) {
            var first_it = std.mem.splitScalar(u8, tokens[1], '/');
            const first = try std.fmt.parseInt(i32, first_it.first(), 10);
            var second_it = std.mem.splitScalar(u8, tokens[2], '/');
            const second = try std.fmt.parseInt(i32, second_it.first(), 10);
            var third_it = std.mem.splitScalar(u8, tokens[3], '/');
            const third = try std.fmt.parseInt(i32, third_it.first(), 10);

            try self.faces.append(self.allocator, .{ first, second, third });
        } else {
            continue;
        }
    }
}

pub fn getVertex(self: *Self, face_idx: i32) [3]f32 {
    return self.vertices.items[@intCast(face_idx - 1)];
}

pub fn deinit(self: *Self) void {
    self.vertices.deinit(self.allocator);
    self.faces.deinit(self.allocator);
}
