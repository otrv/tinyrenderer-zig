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

fn calcSignedTriangleArea(ax: i32, ay: i32, bx: i32, by: i32, cx: i32, cy: i32) f64 {
    const fax: f64 = @floatFromInt(ax);
    const fay: f64 = @floatFromInt(ay);
    const fbx: f64 = @floatFromInt(bx);
    const fby: f64 = @floatFromInt(by);
    const fcx: f64 = @floatFromInt(cx);
    const fcy: f64 = @floatFromInt(cy);

    return 0.5 * (fax * (fby - fcy) + fbx * (fcy - fay) + fcx * (fay - fby));
}

fn drawTriangle(
    a: math.Vec(3, i32),
    b: math.Vec(3, i32),
    c: math.Vec(3, i32),
    zbuffer: *TGAImage,
    framebuffer: *TGAImage,
    color: TGAImage.Color,
) void {
    const box_min_x = @max(
        @as(i32, 0),
        std.mem.min(i32, &.{ a[0], b[0], c[0] }),
    );
    const box_max_x = @min(
        @as(i32, width),
        std.mem.max(i32, &.{ a[0], b[0], c[0] }),
    );
    const box_min_y = @max(
        @as(i32, 0),
        std.mem.min(i32, &.{ a[1], b[1], c[1] }),
    );
    const box_max_y = @min(
        @as(i32, height),
        std.mem.max(i32, &.{ a[1], b[1], c[1] }),
    );

    const total_area = calcSignedTriangleArea(a[0], a[1], b[0], b[1], c[0], c[1]);
    if (total_area < 1) return;

    var x = box_min_x;
    while (x < box_max_x) : (x += 1) {
        var y = box_min_y;
        while (y < box_max_y) : (y += 1) {
            // use barycentric coordinates to determine if the point belongs in the trinangle
            const alpha = calcSignedTriangleArea(x, y, b[0], b[1], c[0], c[1]) / total_area;
            const beta = calcSignedTriangleArea(x, y, c[0], c[1], a[0], a[1]) / total_area;
            const gamma = calcSignedTriangleArea(x, y, a[0], a[1], b[0], b[1]) / total_area;

            if (alpha < 0 or beta < 0 or gamma < 0) continue;

            const depth_calc = alpha * @as(f64, @floatFromInt(a[2])) + beta * @as(f64, @floatFromInt(b[2])) + gamma * @as(f64, @floatFromInt(c[2]));
            const z: u8 = @intFromFloat(std.math.clamp(depth_calc, 0.0, 255.0));

            if (z <= zbuffer.get(x, y)[0]) continue;

            zbuffer.set(x, y, .{ .bgra = .{ z, z, z, z } });
            framebuffer.set(x, y, color);
        }
    }
}

fn project(v: math.Vec(3, f32)) math.Vec(3, i32) {
    return .{
        @intFromFloat((v[0] + 1) * width / 2),
        @intFromFloat((v[1] + 1) * height / 2),
        @intFromFloat((v[2] + 1) * 255 / 2),
    };
}

fn persp(v: math.Vec(3, f32), z: f32) math.Vec(3, f32) {
    const factor = 1.0 - (v[2] / z);
    return .{
        v[0] / factor,
        v[1] / factor,
        v[2] / factor,
    };
}

pub fn main(init: std.process.Init) !void {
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
        const a = project(
            persp(
                math.rot3D(f32, model.getVertex(face[0]), std.math.degreesToRadians(30.0)),
                3,
            ),
        );
        const b = project(
            persp(
                math.rot3D(f32, model.getVertex(face[1]), std.math.degreesToRadians(30.0)),
                3,
            ),
        );
        const c = project(
            persp(
                math.rot3D(f32, model.getVertex(face[2]), std.math.degreesToRadians(30.0)),
                3,
            ),
        );

        var rnd: TGAImage.Color = .{ .bgra = .{ 0, 0, 0, 255 } };
        for (0..3) |i| rnd.bgra[i] = rand.uintLessThan(u8, 255);

        drawTriangle(a, b, c, &zbuffer, &framebuffer, rnd);
    }

    try framebuffer.writeTGAFile(io, "./framebuffer.tga", true, true);
    try zbuffer.writeTGAFile(io, "./zbuffer.tga", true, true);
}
