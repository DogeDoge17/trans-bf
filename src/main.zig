// const arena: std.mem.Allocator = init.arena.allocator();
//
// const args = try init.minimal.args.toSlice(arena);
// for (args) |arg| {
//     std.log.info("arg: {s}", .{arg});
// }

const std = @import("std");
const Io = std.Io;

const LastState = enum(u8) {
    back = '<',
    forward = '>',
    inc = '+',
    dec = '-',
    read = ',',
    write = '.',
    loop = '[',
    end = ']',
    comment,
    none,
};

const State = struct {
    last: LastState = .none,
    whiles: usize = 0,
    chain: usize = 1,
};

const index = "p";
const array = "tape";
const stack_size = 30000;

fn indent(space: usize, output: *Io.Writer) !void {
    _ = try output.writeSplat(&.{"\t"}, space + 1);
}

fn flushInc(state: *State, output: *Io.Writer) !void {
    try indent(state.whiles, output);
    try output.print("{s}[{s}] += {};\n", .{ array, index, state.chain });
}

fn flushDec(state: *State, output: *Io.Writer) !void {
    try indent(state.whiles, output);
    try output.print("{s}[{s}] -= {};\n", .{ array, index, state.chain });
}

fn flushBack(state: *State, output: *Io.Writer) !void {
    try indent(state.whiles, output);
    try output.print("{s} -= {};\n", .{ index, state.chain });
}

fn flushForward(state: *State, output: *Io.Writer) !void {
    try indent(state.whiles, output);
    try output.print("{s} += {};\n", .{ index, state.chain });
}

fn flushComment(output: *Io.Writer) !void {
    try output.writeByte('\n');
}

fn flushChain(state: *State, output: *Io.Writer) !void {
    switch (state.last) {
        .back => try flushBack(state, output),
        .forward => try flushForward(state, output),
        .inc => try flushInc(state, output),
        .dec => try flushDec(state, output),
        .comment => try flushComment(output),
        else => return,
    }

    state.chain = 1;
    state.last = .none;
}

fn parse(input: *Io.Reader, output: *Io.Writer) !void {
    var state: State = .{};

    while (true) {
        const op = input.takeByte() catch break;

        switch (op) {
            '<', '>', '-', '+' => {
                defer state.last = @fromBackingInt(op);

                if (op != @backingInt(state.last))
                    try flushChain(&state, output)
                else
                    state.chain += 1;
            },
            ',' => {
                defer state.last = @fromBackingInt(op);
                try flushChain(&state, output);

                try indent(state.whiles, output);
                try output.print("{s}[{s}] = getchar();\n", .{ array, index });
            },
            '.' => {
                defer state.last = @fromBackingInt(op);
                try flushChain(&state, output);
                try indent(state.whiles, output);
                try output.print("putchar({s}[{s}]);\n", .{ array, index });
            },
            '[' => {
                defer state.last = @fromBackingInt(op);
                try flushChain(&state, output);

                try indent(state.whiles, output);
                try output.print("while({s}[{s}]){c}\n", .{ array, index, '{' });
                state.whiles += 1;
            },
            ']' => {
                if (state.whiles <= 0) {
                    return error.NoLoops;
                }
                defer state.last = @fromBackingInt(op);
                try flushChain(&state, output);

                state.whiles -= 1;

                try indent(state.whiles, output);
                _ = try output.write("}\n");
            },
            '\n', '\r' => {
                try flushChain(&state, output);

                if (state.last == .comment) state.last = .none else try output.writeByte('\n');
            },
            else => {
                if (state.last != .comment) {
                    try flushChain(&state, output);
                    try indent(state.whiles, output);
                    try output.print("// {c}", .{op});
                    state.last = .comment;
                } else {
                    try output.writeByte(op);
                }
            },
        }
    }

    if (state.whiles > 0) {
        return error.UnclosedLoop;
    }

    try flushChain(&state, output);
}

pub fn prologue(output: *Io.Writer) !void {
    try output.print(
        \\#include <stdio.h>
        \\
        \\int main() {c}
        \\{c}size_t {s} = 0;
        \\{c}char {s}[{}] = {c}0{c}; 
        \\
        \\
    , .{ '{', '\t', index, '\t', array, stack_size, '{', '}' });
}

pub fn epilogue(output: *Io.Writer) !void {
    try output.print(
        \\ 
        \\{c}return {s}[{s}];
        \\{c}
        \\
    , .{ '\t', array, index, '}' });
}

fn repeat(comptime s: []const u8, comptime n: usize) [s.len * n]u8 {
    var result: [s.len * n]u8 = undefined;

    inline for (0..n) |i| {
        @memcpy(result[i * s.len ..][0..s.len], s);
    }

    return result;
}

fn sum(comptime s: []const u8) usize {
    var total: usize = 0;

    for (s) |c| {
        total += c;
    }

    return total;
}

fn say(comptime s: []const u8) [sum(s) + (s.len * 2)]u8 {
    var result: [sum(s) + (s.len * 2)]u8 = undefined;
    comptime var offset: usize = 0;

    inline for (s) |c| {
        const got = repeat("+", @intCast(c));

        @memcpy(result[offset..][0..got.len], got[0..]);

        result[offset + got.len] = '.';
        result[offset + got.len + 1] = '>';
        offset += got.len + 2;
    }

    return result;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    // const bf = "prints hello folk" ++ say("hi folk\n") ++ "plays back everything idk<<[-.]" ++ say("\n");
    // const bf = "+[>+++++++++++++++++++++++++++++++++.]";
    const bf = @embedFile("test.b");

    var reader: std.Io.Reader = .fixed(bf);
    std.debug.print("{s}\n", .{bf});

    try prologue(stdout_writer);
    try parse(&reader, stdout_writer);
    try epilogue(stdout_writer);

    try stdout_writer.flush();
}
