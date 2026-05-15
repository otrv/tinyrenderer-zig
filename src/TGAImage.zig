const std = @import("std");
const Io = std.Io;
const builtin = @import("builtin");
const native_endian = builtin.cpu.arch.endian();

const Self = @This();

pub const Format = enum(u8) {
    grayscale = 1,
    rgb = 3,
    rgba = 4,
};

pub const Color = struct {
    bgra: [4]u8 = .{ 0, 0, 0, 0 },
};

const Header = extern struct {
    idlength: u8 = 0,
    colormaptype: u8 = 0,
    datatypecode: u8 = 0,
    colormaporigin: u16 align(1) = 0,
    colormaplength: u16 align(1) = 0,
    colormapdepth: u8 = 0,
    x_origin: u16 align(1) = 0,
    y_origin: u16 align(1) = 0,
    width: u16 align(1) = 0,
    height: u16 align(1) = 0,
    bitsperpixel: u8 = 0,
    imagedescriptor: u8 = 0,
};

comptime {
    std.debug.assert(@sizeOf(Header) == 18);
}

pub const Error = error{
    BadFormat,
    UnknownDataType,
    TooManyPixels,
};

w: u16,
h: u16,
bpp: Format,
data: std.ArrayList(u8),
allocator: std.mem.Allocator,

pub fn init(allocator: std.mem.Allocator, w: u16, h: u16, bpp: Format) std.mem.Allocator.Error!Self {
    const nbytes: usize = @as(usize, w) * @as(usize, h) * @intFromEnum(bpp);
    var data: std.ArrayList(u8) = .empty;
    try data.resize(allocator, nbytes);
    @memset(data.items, 0);
    return .{
        .w = w,
        .h = h,
        .bpp = bpp,
        .data = data,
        .allocator = allocator,
    };
}

pub fn deinit(self: *Self) void {
    self.data.deinit(self.allocator);
}

pub fn readTGAFile(self: *Self, io: Io, filename: []const u8) !void {
    const file = Io.Dir.cwd().openFile(io, filename, .{}) catch |err| {
        std.log.err("can't open file {s}: {t}", .{ filename, err });
        return err;
    };
    defer file.close(io);

    var read_buffer: [4096]u8 = undefined;
    var file_reader = Io.File.Reader.init(file, io, &read_buffer);
    const reader = &file_reader.interface;

    const header = reader.takeStruct(Header, .little) catch |err| {
        std.log.err("an error occured while reading the header: {t}", .{err});
        return err;
    };

    self.w = header.width;
    self.h = header.height;
    const bpp_val = header.bitsperpixel >> 3;
    self.bpp = std.meta.intToEnum(Format, bpp_val) catch {
        std.log.err("bad bpp value {d}", .{bpp_val});
        return Error.BadFormat;
    };
    if (self.w == 0 or self.h == 0) {
        std.log.err("bad width/height value", .{});
        return Error.BadFormat;
    }

    const nbytes: usize = @as(usize, self.w) * @as(usize, self.h) * @intFromEnum(self.bpp);
    try self.data.resize(self.allocator, nbytes);
    @memset(self.data.items, 0);

    switch (header.datatypecode) {
        2, 3 => reader.readSliceAll(self.data.items) catch |err| {
            std.log.err("an error occured while reading the data: {t}", .{err});
            return err;
        },
        10, 11 => self.loadRleData(reader) catch |err| {
            std.log.err("an error occured while reading the data: {t}", .{err});
            return err;
        },
        else => {
            std.log.err("unknown file format {d}", .{header.datatypecode});
            return Error.UnknownDataType;
        },
    }

    if ((header.imagedescriptor & 0x20) == 0) self.flipVertically();
    if ((header.imagedescriptor & 0x10) != 0) self.flipHorizontally();

    std.log.info("{d}x{d}/{d}", .{ self.w, self.h, @intFromEnum(self.bpp) * 8 });
}

fn loadRleData(self: *Self, reader: *Io.Reader) !void {
    const bpp: usize = @intFromEnum(self.bpp);
    const pixelcount: usize = @as(usize, self.w) * @as(usize, self.h);
    var currentpixel: usize = 0;
    var currentbyte: usize = 0;
    var colorbuffer: [4]u8 = .{ 0, 0, 0, 0 };

    while (currentpixel < pixelcount) {
        const chunkheader = try reader.takeByte();
        if (chunkheader < 128) {
            const count: usize = @as(usize, chunkheader) + 1;
            for (0..count) |_| {
                try reader.readSliceAll(colorbuffer[0..bpp]);
                for (0..bpp) |t| {
                    self.data.items[currentbyte] = colorbuffer[t];
                    currentbyte += 1;
                }
                currentpixel += 1;
                if (currentpixel > pixelcount) return Error.TooManyPixels;
            }
        } else {
            const count: usize = @as(usize, chunkheader) - 127;
            try reader.readSliceAll(colorbuffer[0..bpp]);
            for (0..count) |_| {
                for (0..bpp) |t| {
                    self.data.items[currentbyte] = colorbuffer[t];
                    currentbyte += 1;
                }
                currentpixel += 1;
                if (currentpixel > pixelcount) return Error.TooManyPixels;
            }
        }
    }
}

pub fn writeTGAFile(self: *const Self, io: Io, filename: []const u8, vflip: bool, rle: bool) !void {
    const developer_area_ref = [_]u8{ 0, 0, 0, 0 };
    const extension_area_ref = [_]u8{ 0, 0, 0, 0 };
    const footer = "TRUEVISION-XFILE.\x00".*;

    const file = Io.Dir.cwd().createFile(io, filename, .{}) catch |err| {
        std.log.err("can't open file {s}: {t}", .{ filename, err });
        return err;
    };
    defer file.close(io);

    var write_buffer: [4096]u8 = undefined;
    var file_writer = Io.File.Writer.init(file, io, &write_buffer);
    const writer = &file_writer.interface;

    const bpp: u8 = @intFromEnum(self.bpp);
    var header: Header = .{
        .bitsperpixel = bpp << 3,
        .width = self.w,
        .height = self.h,
        .datatypecode = if (self.bpp == .grayscale)
            (if (rle) 11 else 3)
        else
            (if (rle) 10 else 2),
        .imagedescriptor = if (vflip) 0x00 else 0x20,
    };
    if (native_endian != .little) std.mem.byteSwapAllFields(Header, &header);

    writeAllOrLog(writer, std.mem.asBytes(&header)) catch |err| return err;

    if (!rle) {
        try writeAllOrLog(writer, self.data.items);
    } else {
        try self.unloadRleData(writer);
    }

    try writeAllOrLog(writer, &developer_area_ref);
    try writeAllOrLog(writer, &extension_area_ref);
    try writeAllOrLog(writer, &footer);
    try file_writer.end();
}

fn writeAllOrLog(writer: *Io.Writer, bytes: []const u8) !void {
    writer.writeAll(bytes) catch |err| {
        std.log.err("can't dump the tga file: {t}", .{err});
        return err;
    };
}

fn unloadRleData(self: *const Self, writer: *Io.Writer) !void {
    const max_chunk_length: u8 = 128;
    const bpp: usize = @intFromEnum(self.bpp);
    const npixels: usize = @as(usize, self.w) * @as(usize, self.h);
    var curpix: usize = 0;
    while (curpix < npixels) {
        const chunkstart = curpix * bpp;
        var curbyte = curpix * bpp;
        var run_length: u8 = 1;
        var raw = true;
        while (curpix + run_length < npixels and run_length < max_chunk_length) {
            var succ_eq = true;
            var t: usize = 0;
            while (succ_eq and t < bpp) : (t += 1) {
                succ_eq = self.data.items[curbyte + t] == self.data.items[curbyte + t + bpp];
            }
            curbyte += bpp;
            if (run_length == 1) raw = !succ_eq;
            if (raw and succ_eq) {
                run_length -= 1;
                break;
            }
            if (!raw and !succ_eq) break;
            run_length += 1;
        }
        curpix += run_length;
        try writer.writeByte(if (raw) run_length - 1 else run_length + 127);
        const nbytes: usize = if (raw) @as(usize, run_length) * bpp else bpp;
        try writer.writeAll(self.data.items[chunkstart .. chunkstart + nbytes]);
    }
}

pub fn set(self: *Self, x: i32, y: i32, c: Color) void {
    if (self.data.items.len == 0 or x < 0 or y < 0 or x >= self.w or y >= self.h) return;
    const bpp: usize = @intFromEnum(self.bpp);
    const idx: usize = (@as(usize, @intCast(x)) + @as(usize, @intCast(y)) * self.w) * bpp;
    @memcpy(self.data.items[idx .. idx + bpp], c.bgra[0..bpp]);
}

pub fn get(self: *Self, x: i32, y: i32) []u8 {
    const bpp: usize = @intFromEnum(self.bpp);
    const idx: usize = (@as(usize, @intCast(x)) + @as(usize, @intCast(y)) * self.w) * bpp;
    return self.data.items[idx .. idx + bpp];
}

pub fn flipHorizontally(self: *Self) void {
    const bpp: usize = @intFromEnum(self.bpp);
    var i: usize = 0;
    while (i < self.w / 2) : (i += 1) {
        var j: usize = 0;
        while (j < self.h) : (j += 1) {
            var b: usize = 0;
            while (b < bpp) : (b += 1) {
                const a_idx = (i + j * self.w) * bpp + b;
                const b_idx = (self.w - 1 - i + j * self.w) * bpp + b;
                std.mem.swap(u8, &self.data.items[a_idx], &self.data.items[b_idx]);
            }
        }
    }
}

pub fn flipVertically(self: *Self) void {
    const bpp: usize = @intFromEnum(self.bpp);
    var i: usize = 0;
    while (i < self.w) : (i += 1) {
        var j: usize = 0;
        while (j < self.h / 2) : (j += 1) {
            var b: usize = 0;
            while (b < bpp) : (b += 1) {
                const a_idx = (i + j * self.w) * bpp + b;
                const b_idx = (i + (self.h - 1 - j) * self.w) * bpp + b;
                std.mem.swap(u8, &self.data.items[a_idx], &self.data.items[b_idx]);
            }
        }
    }
}
