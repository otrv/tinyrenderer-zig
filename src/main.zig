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
    ar: i32,
    ag: i32,
    ab: i32,
    bx: i32,
    by: i32,
    br: i32,
    bg: i32,
    bb: i32,
    cx: i32,
    cy: i32,
    cr: i32,
    cg: i32,
    cb: i32,
    framebuffer: *TGAImage,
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
            if (alpha > 0.1 and beta > 0.1 and gamma > 0.1) continue;

            const r: u8 = @intFromFloat(alpha * ar + beta * br + gamma * cr);
            const g: u8 = @intFromFloat(alpha * ag + beta * bg + gamma * cg);
            const b: u8 = @intFromFloat(alpha * ab + beta * bb + gamma * cb);

            framebuffer.set(x, y, .{ .bgra = .{ b, g, r, 1 } });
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

    // var args_iter = init.minimal.args.iterate();
    // _ = args_iter.next();
    // const model_path = args_iter.next();
    // if (model_path == null) {
    //     return error.NoArg;
    // }

    var framebuffer = try TGAImage.init(gpa, width, height, TGAImage.Format.rgb);
    defer framebuffer.deinit();

    const ax = 17;
    const ay = 4;
    const bx = 55;
    const by = 39;
    const cx = 23;
    const cy = 59;
    const ar = 0;
    const ag = 0;
    const ab = 255;
    const br = 255;
    const bg = 0;
    const bb = 0;
    const cr = 0;
    const cg = 255;
    const cb = 0;

    drawTriangle(ax, ay, ar, ag, ab, bx, by, br, bg, bb, cx, cy, cr, cg, cb, &framebuffer);

    try framebuffer.writeTGAFile(io, "./framebuffer.tga", true, true);
}
