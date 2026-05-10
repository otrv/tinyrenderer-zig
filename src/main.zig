const std = @import("std");
const Io = std.Io;
const TGAImage = @import("./TGAImage.zig");
const Model = @import("./Model.zig");

const width = 800;
const height = 800;

const white: TGAImage.Color = .{ .bgra = .{ 255, 255, 255, 255 } };
const green: TGAImage.Color = .{ .bgra = .{ 0, 255, 0, 255 } };
const red: TGAImage.Color = .{ .bgra = .{ 0, 0, 255, 255 } };
const blue: TGAImage.Color = .{ .bgra = .{ 255, 128, 64, 255 } };
const yellow: TGAImage.Color = .{ .bgra = .{ 0, 200, 255, 255 } };

fn drawLine(ax_in: i32, ay_in: i32, bx_in: i32, by_in: i32, framebuffer: *TGAImage, color: TGAImage.Color) void {
    var ax = ax_in;
    var ay = ay_in;
    var bx = bx_in;
    var by = by_in;

    const is_steep = @abs(ax - bx) < @abs(ay - by);
    if (is_steep) {
        std.mem.swap(i32, &ax, &ay);
        std.mem.swap(i32, &bx, &by);
    }

    if (ax > bx) {
        std.mem.swap(i32, &ax, &bx);
        std.mem.swap(i32, &ay, &by);
    }

    const f_ax: f32 = @floatFromInt(ax);
    const f_ay: f32 = @floatFromInt(ay);
    const f_bx: f32 = @floatFromInt(bx);
    const f_by: f32 = @floatFromInt(by);

    var x: i32 = ax;
    while (x < bx) : (x += 1) {
        const t = (@as(f32, @floatFromInt(x)) - f_ax) / (f_bx - f_ax);
        const y: i32 = @intFromFloat(@round(f_ay + (f_by - f_ay) * t));

        if (is_steep) {
            framebuffer.set(y, x, color);
        } else {
            framebuffer.set(x, y, color);
        }
    }
}

fn project(v: [3]f32) [2]i32 {
    return .{
        @intFromFloat((v[0] + 1) * width / 2),
        // Second, since the input models are scaled to have fit in the
        // [-1,1]^3 world coordinates,
        @intFromFloat((v[1] + 1) * height / 2),
    }; // we want to shift the vector (x,y) and
    // then scale it to span the entire screen.
}

pub fn main(init: std.process.Init) !void {
    const gpa: std.mem.Allocator = init.gpa;
    const io = init.io;

    var framebuffer = try TGAImage.init(gpa, width, height, TGAImage.Format.rgb);
    defer framebuffer.deinit();

    var model = try Model.init(gpa);
    defer model.deinit();

    try model.loadObj(io, "./obj/diablo3_pose/diablo3_pose.obj");

    for (model.faces.items) |face| {
        const a = project(model.getVertex(face[0]));
        const b = project(model.getVertex(face[1]));
        const c = project(model.getVertex(face[2]));

        drawLine(a[0], a[1], b[0], b[1], &framebuffer, red);
        drawLine(c[0], c[1], b[0], b[1], &framebuffer, red);
        drawLine(c[0], c[1], a[0], a[1], &framebuffer, red);
        drawLine(a[0], a[1], c[0], c[1], &framebuffer, red);
    }

    try framebuffer.writeTGAFile(io, "./framebuffer.tga", true, true);
}
