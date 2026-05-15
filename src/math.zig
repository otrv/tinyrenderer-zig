pub fn Vec(comptime T: type, len: comptime_int) type {
    return @Vector(len, T);
}

pub fn dot(T: type, a: T, b: T) T {
    return @reduce(.Add, a * b);
}

pub fn Matrix(comptime T: type, size: comptime_int) type {
    return struct {
        const Self = @This();
        const VecType = @Vector(size, T);

        rows: [size]VecType,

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
                    dest.rows[r][c] = dot(VecType, self.rows[r] * b_cols[c]);
                }
            }
        }

        pub fn transpose(self: Self) Self {
            var dest = Self.zero();
            inline for (0..size) |i| {
                dest.rows[i] = self.col(i);
            }
            return dest;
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
