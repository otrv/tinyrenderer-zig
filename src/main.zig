const std = @import("std");
const Io = std.Io;
const TGAImage = @import("./TGAImage.zig");
const Model = @import("./Model.zig");
const math = @import("math.zig");

const width = 800;
const height = 800;

const white: TGAImage.Color = .{ .bgra = .{ 255, 255, 255, 255 } };
const green: TGAImage.Color = .{ .bgra = .{ 0, 255, 0, 255 } };
const red: TGAImage.Color = .{ .bgra = .{ 0, 0, 255, 255 } };
const blue: TGAImage.Color = .{ .bgra = .{ 255, 128, 64, 255 } };
const yellow: TGAImage.Color = .{ .bgra = .{ 0, 200, 255, 255 } };

fn calcTriangleArea(ax: i32, ay: i32, bx: i32, by: i32, cx: i32, cy: i32) f64 {
    const fax: f64 = @floatFromInt(ax);
    const fay: f64 = @floatFromInt(ay);
    const fbx: f64 = @floatFromInt(bx);
    const fby: f64 = @floatFromInt(by);
    const fcx: f64 = @floatFromInt(cx);
    const fcy: f64 = @floatFromInt(cy);

    return 0.5 * (fax * (fby - fcy) + fbx * (fcy - fay) + fcx * (fay - fby));
}

fn drawTriangle(
    ax: i32,
    ay: i32,
    az: i32,
    bx: i32,
    by: i32,
    bz: i32,
    cx: i32,
    cy: i32,
    cz: i32,
    zbuffer: *TGAImage,
    framebuffer: *TGAImage,
    color: TGAImage.Color,
) void {
    const box_min_x = std.mem.min(i32, &.{ ax, bx, cx });
    const box_max_x = std.mem.max(i32, &.{ ax, bx, cx });
    const box_min_y = std.mem.min(i32, &.{ ay, by, cy });
    const box_max_y = std.mem.max(i32, &.{ ay, by, cy });

    const total_area = calcTriangleArea(ax, ay, bx, by, cx, cy);
    if (total_area < 1) return;

    var x = box_min_x;
    while (x < box_max_x) : (x += 1) {
        var y = box_min_y;
        while (y < box_max_y) : (y += 1) {
            // use barycentric coordinates to determine if the point belongs in the trinangle
            const alpha = calcTriangleArea(x, y, bx, by, cx, cy) / total_area;
            const beta = calcTriangleArea(x, y, cx, cy, ax, ay) / total_area;
            const gamma = calcTriangleArea(x, y, ax, ay, bx, by) / total_area;

            if (alpha < 0 or beta < 0 or gamma < 0) continue;

            const z: u8 = @trunc(alpha * az + beta * bz + gamma * cz);

            if (z <= zbuffer.get(x, y)[0]) continue;

            zbuffer.set(x, y, .{ .bgra = .{ z, z, z, z } });
            framebuffer.set(x, y, color);
        }
    }
}

fn project(v: [3]f32) [3]i32 {
    return .{
        @intFromFloat((v[0] + 1) * width / 2),
        @intFromFloat((v[1] + 1) * height / 2),
        @intFromFloat((v[2] + 1) * 255 / 2),
    };
}

pub fn main(init: std.process.Init) !void {
    const foo = math.Matrix(i32, 4).identity();
    std.debug.print("{}", .{foo});

    const gpa: std.mem.Allocator = init.gpa;
    const io = init.io;

    var args_iter = init.minimal.args.iterate();
    _ = args_iter.next();
    const model_path = args_iter.next();
    if (model_path == null) {
        return error.NoArg;
    }

    var framebuffer = try TGAImage.init(gpa, width, height, TGAImage.Format.rgb);
    defer framebuffer.deinit();

    var zbuffer = try TGAImage.init(gpa, width, height, TGAImage.Format.grayscale);
    defer zbuffer.deinit();

    var model = try Model.init(gpa);
    try model.loadObj(io, model_path.?);
    defer model.deinit();

    var prng = std.Random.DefaultPrng.init(0);
    const rand = prng.random();

    for (model.faces.items) |face| {
        const a = project(model.getVertex(face[0]));
        const b = project(model.getVertex(face[1]));
        const c = project(model.getVertex(face[2]));

        var rnd: TGAImage.Color = .{ .bgra = .{ 0, 0, 0, 255 } };
        for (0..3) |i| rnd.bgra[i] = rand.uintLessThan(u8, 255);

        drawTriangle(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2], &zbuffer, &framebuffer, rnd);
    }

    try framebuffer.writeTGAFile(io, "./framebuffer.tga", true, true);
    try zbuffer.writeTGAFile(io, "./zbuffer.tga", true, true);
}
