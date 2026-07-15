const std = @import("std");
const Io = std.Io;

const zig = @import("zig");

const ProgramError = error{
    LanguagNotSupported,
    NotDirectory,
    NoFiles,
    Mismatch,
    ResponseFailure,
    UserCancelled,
    MkdirFailed,
    MergeFailed,
};

fn addsubs(allocator: std.mem.Allocator, jobs: u32, dir: []const u8, videoformat: []const u8, subformat: []const u8, lang: []const u8, sync: bool) ProgramError!void {
    const langs = std.StaticStringMap([]const u8).initComptime(.{
        .{ "jpn", "Japanese" },
        .{ "eng", "English" },
        .{ "spa", "Spanish" },
        .{ "fre", "French" },
        .{ "chi", "Chinese" },
        .{ "kor", "Korean" },
        .{ "deu", "German" },
        .{ "por", "Portuguese" },
        .{ "ita", "Italian" },
        .{ "rus", "Russian" },
        .{ "zhs", "Chinese Simplified" },
        .{ "zht", "Chinese Traditional" },
        .{ "und", "Undetermined" },
        .{ "fre", "French" },
        .{ "ara", "Arabic" },
        .{ "hin", "Hindi" },
        .{ "ben", "Bengali" },
        .{ "pan", "Punjabi" },
        .{ "jav", "Javanese" },
        .{ "kor", "Korean" },
        .{ "tam", "Tamil" },
        .{ "tel", "Telugu" },
        .{ "vie", "Vietnamese" },
        .{ "urd", "Urdu" },
        .{ "tur", "Turkish" },
        .{ "tha", "Thai" },
        .{ "pol", "Polish" },
        .{ "ukr", "Ukrainian" },
        .{ "fin", "Finnish" },
    });

    const language = try langs.get(lang) orelse ProgramError.LanguagNotSupported;

    var videofiles = try std.ArrayList([]u8).initCapacity(allocator, 12);
    defer videofiles.deinit();
    var subfiles = try std.ArrayList([]u8).initCapacity(allocator, 12);
    defer subfiles.deinit();

    const folder = try std.fs.cwd().openDir(dir, .{ .iterate = true }) orelse ProgramError.NotDirectory;
    defer folder.close();

    var f_it = folder.iterate();
    while (try f_it.next()) |entry| {
        if (entry.kind != .file) continue;

        const name = entry.name;
        if (std.mem.endsWith(u8, name, videoformat)) {
            try videofiles.append(allocator, name);
        } else if (std.mem.endsWith(u8, name, subformat)) {
            try subfiles.append(allocator, name);
        }
    }

    std.mem.sort([]const u8, videofiles.items, std.sort.asc([]const u8));
    std.mem.sort([]const u8, subfiles.items, std.sort.asc([]const u8));

    if (videofiles.items.len != subfiles.items.len) {
        return ProgramError.Mismatch;
    }

    // pre-action
    const stdout = std.io.getStdOut().writer();
    try stdout.writeAll("Joining the following sub files to video files:\n");
    for (videofiles.items, subfiles.items) |vid, sub| {
        try stdout.print("{s}\t{s}\n", .{ vid, sub });
    }

    // confirm
    try stdout.writeAll("Are these pairs correct? (Y/n): ");
    const stdin = std.io.getStdIn().reader();
    var buf: [6]u8 = undefined;
    const input = try stdin.readUntilDelimiterOrEof(&buf, '\n') orelse return ProgramError.UserCancelled;
    const trimmed = std.mem.trim(u8, input, " \r\n");
    if (std.ascii.eqlIgnoreCase(trimmed, "n") or
        std.ascii.eqlIgnoreCase(trimmed, "no"))
    {
        try std.debug.print("You said no.\n");
    } else {
        return ProgramError.UserCancelled;
    }
    try std.debug.print("You said yes.\n");

    // create output folder
    const output_dir = try std.fs.path.join(allocator, &.{ dir, "output" });
    defer allocator.free(output_dir);
    try std.fs.cwd().makePath(output_dir);
    std.debug.print("Created: {s}\n", .{output_dir});

    // parallel tasks
    var pool: std.Thread.Pool = undefined;
    try pool.init(.{
        .allocator = allocator,
        .n_jobs = jobs,
    });
    defer pool.deinit();

    for (videofiles.items, subfiles.items) |v, s| {
        try task(allocator, dir, v, s, language, sync);
    }

    pool.deinit();
}

fn task(allocator: std.mem.Allocator, output_dir: []const u8, vid: []const u8, sub: []const u8, language: []const u8, sync: bool) ProgramError!void {
    if (sync) {
        try ffs(allocator, vid, sub, sub);
    }
    try mkvmerge(allocator, output_dir, vid, sub, language);
}

fn mkvmerge(allocator: std.mem.Allocator, output_dir: []const u8, vid: []const u8, sub: []const u8, language: []const u8) ProgramError!void {
    const output_vid = try std.fs.path.join(allocator, &.{ output_dir, vid });
    defer allocator.free(output_vid);
    const lang = try std.fmt.allocPrint(allocator, "0:{s}", language);
    defer allocator.free(lang);

    const argv: [9][]const u8 = &[_][]const u8{
        "mkvmerge",
        "-o",
        output_vid,
        vid,
        "--language",
        lang,
        "--track-name",
        lang,
        sub,
    };
    std.debug.print("mkvmerge command: {s}\n", &std.mem.join(allocator, " ", argv));
    defer for (argv) |args| allocator.free(args);

    var child = std.process.Child.init(argv, allocator);
    const term = try child.spawnAndWait();
    if (term.Exited != 0) return ProgramError.MergeFailed;
}

fn ffs(allocator: std.mem.Allocator, vid: []const u8, sub: []const u8, sub_out: []const u8) ProgramError!void {
    const argv: [9][]const u8 = &[_][]const u8{
        "ffs",
        try allocator.dupe(u8, vid), // maybe allocator.dupe doesn't matter
        "-i",
        try allocator.dupe(u8, sub),
        "-o",
        try allocator.dupe(u8, sub_out),
    };
    defer for (argv) |args| allocator.free(args);

    var child = std.process.Child.init(argv, allocator);
    const term = try child.spawnAndWait();
    if (term.Exited != 0) return ProgramError.MergeFailed;
}

pub fn main(init: std.process.Init) !void {
    // Prints to stderr, unbuffered, ignoring potential errors.
    std.debug.print("All your {s} are belong to us.\n", .{"codebase"});

    // This is appropriate for anything that lives as long as the process.
    const arena: std.mem.Allocator = init.arena.allocator();

    // Accessing command line arguments:
    const args = try init.minimal.args.toSlice(arena);
    for (args) |arg| {
        std.log.info("arg: {s}", .{arg});
    }

    // In order to do I/O operations need an `Io` instancepacman .
    const io = init.io;

    // Stdout is for the actual output of your application, for example if you
    // are implementing gzip, then only the compressed bytes should be sent to
    // stdout, not any debugging messages.
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    try zig.printAnotherMessage(stdout_writer);

    try stdout_writer.flush(); // Don't forget to flush!
}

test "simple test" {
    const gpa = std.testing.allocator;
    var list: std.ArrayList(i32) = .empty;
    defer list.deinit(gpa); // Try commenting this out and see if zig detects the memory leak!
    try list.append(gpa, 42);
    try std.testing.expectEqual(@as(i32, 42), list.pop());
}

test "fuzz example" {
    try std.testing.fuzz({}, testOne, .{});
}

fn testOne(context: void, smith: *std.testing.Smith) !void {
    _ = context;
    // Try passing `--fuzz` to `zig build test` and see if it manages to fail this test case!

    const gpa = std.testing.allocator;
    var list: std.ArrayList(u8) = .empty;
    defer list.deinit(gpa);
    while (!smith.eos()) switch (smith.value(enum { add_data, dup_data })) {
        .add_data => {
            const slice = try list.addManyAsSlice(gpa, smith.value(u4));
            smith.bytes(slice);
        },
        .dup_data => {
            if (list.items.len == 0) continue;
            if (list.items.len > std.math.maxInt(u32)) return error.SkipZigTest;
            const len = smith.valueRangeAtMost(u32, 1, @min(32, list.items.len));
            const off = smith.valueRangeAtMost(u32, 0, @intCast(list.items.len - len));
            try list.appendSlice(gpa, list.items[off..][0..len]);
            try std.testing.expectEqualSlices(
                u8,
                list.items[off..][0..len],
                list.items[list.items.len - len ..],
            );
        },
    };
}
