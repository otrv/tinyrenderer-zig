const std = @import("std");

pub fn Vec(comptime size: comptime_int, comptime T: type) type {
    return @Vector(size, T);
}

pub fn dot(comptime size: comptime_int, comptime T: type, a: Vec(size, T), b: Vec(size, T)) T {
    return @reduce(.Add, a * b);
}

pub fn rot3D(comptime T: type, v: Vec(3, T), rad: T) Vec(3, T) {
    var Ry: Matrix(3, T) = Matrix(3, T).fromRows(.{
        .{ std.math.cos(rad), 0.0, std.math.sin(rad) },
        .{ 0.0, 1.0, 0.0 },
        .{ -std.math.sin(rad), 0.0, std.math.cos(rad) },
    });
    return Ry.transform(v);
}

pub fn Matrix(
    comptime size: comptime_int,
    comptime T: type,
) type {
    return struct {
        const Self = @This();
        const VecType = Vec(size, T);

        rows: [size]VecType,

        pub fn fromRows(rows: [size]VecType) Self {
            return Self{
                .rows = rows,
            };
        }

        pub fn zero() Self {
            return Self{ .rows = [_]VecType{@splat(0)} ** size };
        }

        pub fn identity() Self {
            var ident = Self{ .rows = [_]VecType{@splat(0)} ** size };
            inline for (0..size) |row_idx| {
                ident.rows[row_idx][row_idx] = 1;
            }
            return ident;
        }

        pub fn add(self: Self, b: Self) Self {
            var dest = Self.zero();
            inline for (0..size) |row_idx| {
                dest.rows[row_idx] = self.rows[row_idx] + b.rows[row_idx];
            }
            return dest;
        }

        pub fn sub(self: Self, b: Self) Self {
            var dest = Self.zero();
            inline for (0..size) |row_idx| {
                dest.rows[row_idx] = self.rows[row_idx] - b.rows[row_idx];
            }
            return dest;
        }

        pub fn mul(self: Self, b: Self) Self {
            var dest = Self.zero();

            var b_cols: [size]VecType = undefined;
            inline for (0..size) |i| {
                b_cols[i] = b.col(i);
            }

            inline for (0..size) |r| {
                inline for (0..size) |c| {
                    dest.rows[r][c] = dot(T, size, self.rows[r], b_cols[c]);
                }
            }

            return dest;
        }

        pub fn transpose(self: Self) Self {
            var dest = Self.zero();
            inline for (0..size) |i| {
                dest.rows[i] = self.col(i);
            }
            return dest;
        }

        pub fn transform(self: Self, vec: VecType) VecType {
            var result: VecType = undefined;

            inline for (self.rows, 0..) |row, idx| {
                result[idx] = dot(size, T, row, vec);
            }

            return result;
        }

        fn col(self: Self, comptime col_idx: usize) VecType {
            var cols: VecType = @splat(0);
            inline for (0..size) |row_idx| {
                cols[row_idx] = self.rows[row_idx][col_idx];
            }
            return cols;
        }
    };
}
