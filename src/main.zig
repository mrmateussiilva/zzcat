//! zzcat: como o `cat` quando a saída vai para outro programa, e como o `bat`
//! quando vai para o terminal.
const std = @import("std");
const highlight = @import("highlight.zig");
const Io = std.Io;
const posix = std.posix;
const linux = std.os.linux;

const version = "0.1.0";
const usage =
    \\uso: zzcat [opções] [arquivo...]
    \\
    \\Sem arquivo, ou com `-`, lê a entrada padrão.
    \\
    \\  -n, --number        numera as linhas, mesmo em pipe
    \\  -p, --plain         sem cabeçalho, números nem cores: igual ao cat
    \\  -b, --number-nonblank   numera só as linhas não vazias
    \\  -s, --squeeze-blank     junta linhas vazias seguidas em uma
    \\  -v, --show-nonprinting  mostra bytes de controle como ^X e M-x
    \\  -E, --show-ends         marca o fim de cada linha com $
    \\  -T, --show-tabs         mostra tabs como ^I
    \\  -A, --show-all          o mesmo que -vET
    \\  -e / -t                 o mesmo que -vE / -vT
    \\  -r, --lines A:B     só as linhas de A até B (`A:`, `:B` ou `A`)
    \\  -l, --lang NOME     força a linguagem do realce
    \\  -P, --no-pager      nunca usa o less
    \\      --color QUANDO  auto, always ou never
    \\  -h, --help          esta ajuda
    \\  -V, --version       versão
    \\
;

const When = enum { auto, always, never };

const Options = struct {
    number: bool = false,
    plain: bool = false,
    number_nonblank: bool = false,
    squeeze: bool = false,
    nonprinting: bool = false,
    ends: bool = false,
    tabs: bool = false,
    pager: bool = true,
    color: When = .auto,
    lang: ?*const highlight.Lang = null,
    first: u64 = 1,
    last: u64 = std.math.maxInt(u64),

    /// Alguma opção que troca bytes por símbolos.
    fn visible(self: Options) bool {
        return self.nonprinting or self.ends or self.tabs;
    }

    fn range(self: Options) bool {
        return self.first != 1 or self.last != std.math.maxInt(u64);
    }
};

const ParseError = error{ Usage, Help, Version };

/// `files` recebe os argumentos que não são opções.
fn parseArgs(args: []const []const u8, files: *std.ArrayList([]const u8), gpa: std.mem.Allocator) (ParseError || std.mem.Allocator.Error)!Options {
    var o: Options = .{};
    var i: usize = 0;
    var only_files = false;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (only_files or arg.len < 2 or arg[0] != '-') {
            try files.append(gpa, arg);
        } else if (std.mem.eql(u8, arg, "--")) {
            only_files = true;
        } else if (arg[1] == '-') {
            const eq = std.mem.findScalar(u8, arg, '=');
            const name = arg[2 .. eq orelse arg.len];
            var value: ?[]const u8 = if (eq) |at| arg[at + 1 ..] else null;
            const takes_value = std.mem.eql(u8, name, "lines") or std.mem.eql(u8, name, "lang") or std.mem.eql(u8, name, "color");
            if (takes_value and value == null) {
                i += 1;
                if (i == args.len) return error.Usage;
                value = args[i];
            }
            if (!takes_value and value != null) return error.Usage;
            if (std.mem.eql(u8, name, "number")) o.number = true //
            else if (std.mem.eql(u8, name, "plain")) o.plain = true //
            else if (std.mem.eql(u8, name, "show-all")) {
                o.nonprinting = true;
                o.ends = true;
                o.tabs = true;
            } else if (std.mem.eql(u8, name, "number-nonblank")) o.number_nonblank = true //
            else if (std.mem.eql(u8, name, "squeeze-blank")) o.squeeze = true //
            else if (std.mem.eql(u8, name, "show-nonprinting")) o.nonprinting = true //
            else if (std.mem.eql(u8, name, "show-ends")) o.ends = true //
            else if (std.mem.eql(u8, name, "show-tabs")) o.tabs = true //
            else if (std.mem.eql(u8, name, "no-pager")) o.pager = false //
            else if (std.mem.eql(u8, name, "help")) return error.Help //
            else if (std.mem.eql(u8, name, "version")) return error.Version //
            else if (std.mem.eql(u8, name, "lines")) try parseRange(&o, value.?) //
            else if (std.mem.eql(u8, name, "lang")) o.lang = highlight.byName(value.?) orelse return error.Usage //
            else if (std.mem.eql(u8, name, "color")) o.color = std.meta.stringToEnum(When, value.?) orelse return error.Usage //
            else return error.Usage;
        } else {
            // Opções curtas podem vir juntas: `-pn`, `-lzig`.
            var j: usize = 1;
            while (j < arg.len) : (j += 1) switch (arg[j]) {
                'n' => o.number = true,
                'p' => o.plain = true,
                'b' => o.number_nonblank = true,
                's' => o.squeeze = true,
                'v' => o.nonprinting = true,
                'E' => o.ends = true,
                'T' => o.tabs = true,
                'A' => {
                    o.nonprinting = true;
                    o.ends = true;
                    o.tabs = true;
                },
                'e' => {
                    o.nonprinting = true;
                    o.ends = true;
                },
                't' => {
                    o.nonprinting = true;
                    o.tabs = true;
                },
                'P' => o.pager = false,
                'u' => {}, // o `cat` aceita e ignora
                'h' => return error.Help,
                'V' => return error.Version,
                'r', 'l' => |flag| {
                    var value = arg[j + 1 ..];
                    if (value.len == 0) {
                        i += 1;
                        if (i == args.len) return error.Usage;
                        value = args[i];
                    }
                    if (flag == 'r') try parseRange(&o, value) else o.lang = highlight.byName(value) orelse return error.Usage;
                    break;
                },
                else => return error.Usage,
            };
        }
    }
    return o;
}

fn parseRange(o: *Options, text: []const u8) error{Usage}!void {
    const colon = std.mem.findScalar(u8, text, ':');
    const a = text[0 .. colon orelse text.len];
    const b = if (colon) |at| text[at + 1 ..] else a;
    o.first = if (a.len == 0) 1 else std.fmt.parseInt(u64, a, 10) catch return error.Usage;
    o.last = if (b.len == 0) std.math.maxInt(u64) else std.fmt.parseInt(u64, b, 10) catch return error.Usage;
    if (o.first == 0 or o.last < o.first) return error.Usage;
}

/// O que atravessa de um arquivo para o outro.
const State = struct {
    line_number: u64 = 0,
    at_line_start: bool = true,
    previous_blank: bool = false,
    /// `\r` retido no fim de um arquivo: o `\n` pode estar no próximo.
    pending_cr: bool = false,
    shown: usize = 0,
};

const Mode = struct {
    /// Cabeçalho e números de linha.
    decorate: bool,
    color: bool,
};

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();

    var err_buf: [1024]u8 = undefined;
    var stderr = Io.File.stderr().writerStreaming(io, &err_buf);
    const errors = &stderr.interface;
    defer errors.flush() catch {};

    var files: std.ArrayList([]const u8) = .empty;
    const args = try init.minimal.args.toSlice(arena);
    const o = parseArgs(args[1..], &files, arena) catch |err| switch (err) {
        error.Help, error.Version => {
            const text = if (err == error.Help) usage else "zzcat " ++ version ++ "\n";
            try Io.File.stdout().writeStreamingAll(io, text);
            return 0;
        },
        error.Usage => {
            try errors.writeAll("zzcat: opção inválida; veja zzcat --help\n");
            return 2;
        },
        error.OutOfMemory => return error.OutOfMemory,
    };
    if (files.items.len == 0) try files.append(arena, "-");

    const out_file = Io.File.stdout();
    const tty = try out_file.isTty(io);
    const no_color = if (init.environ_map.get("NO_COLOR")) |v| v.len > 0 else false;
    const mode: Mode = .{
        .decorate = !o.plain and !o.visible() and (tty or o.color == .always),
        .color = !o.plain and !o.visible() and switch (o.color) {
            .always => true,
            .never => false,
            .auto => tty and !no_color,
        },
    };

    // Como o `cat`: morrer em silêncio quando o leitor fecha, como em `| head`.
    setSignal(.PIPE, .{ .handler = posix.SIG.DFL });

    // Lendo do teclado não há o que paginar.
    var from_keyboard = false;
    for (files.items) |f| {
        if (std.mem.eql(u8, f, "-") and try Io.File.stdin().isTty(io)) from_keyboard = true;
    }
    var pager: ?std.process.Child = null;
    if (mode.decorate and tty and o.pager and !from_keyboard) {
        // -F sai direto se couber na tela; -R mostra as cores.
        pager = std.process.spawn(io, .{ .argv = &.{ "less", "-RFX" }, .stdin = .pipe }) catch null;
        if (pager != null) {
            // Ctrl-C e `q` são com o less; o zzcat espera ele sair.
            setSignal(.INT, .{ .handler = ignore });
            setSignal(.PIPE, .{ .handler = ignore });
        }
    }

    const out_buf = try arena.alloc(u8, 64 * 1024);
    var writer = (if (pager) |p| p.stdin.? else out_file).writerStreaming(io, out_buf);
    const out = &writer.interface;

    var status: u8 = 0;
    var state: State = .{};
    for (files.items) |name| {
        show(init, out, name, o, mode, &state) catch |err| {
            // A saída fechou: sair do less antes do fim não é erro.
            if (err == error.WriteFailed) {
                if (pager == null) {
                    try errors.print("zzcat: erro ao escrever: {s}\n", .{@errorName(writer.err.?)});
                    status = 1;
                }
                break;
            }
            out.flush() catch {};
            try errors.print("zzcat: {s}: {s}\n", .{ name, describe(err) });
            try errors.flush();
            status = 1;
        };
    }
    // Não veio `\n` depois: o `\r` sai como é.
    if (state.pending_cr) out.writeByte('\r') catch {};
    out.flush() catch {
        if (pager == null) status = 1;
    };
    if (pager) |*p| {
        p.stdin.?.close(io);
        p.stdin = null;
        _ = try p.wait(io);
    }
    return status;
}

fn ignore(_: posix.SIG) callconv(.c) void {}

fn setSignal(signal: posix.SIG, handler: @FieldType(posix.Sigaction, "handler")) void {
    const action: posix.Sigaction = .{ .handler = handler, .mask = posix.sigemptyset(), .flags = 0 };
    posix.sigaction(signal, &action, null);
}

fn describe(err: anyerror) []const u8 {
    return switch (err) {
        error.FileNotFound => "arquivo não encontrado",
        error.AccessDenied, error.PermissionDenied => "sem permissão",
        error.IsDir => "é uma pasta",
        error.InputIsOutput => "a entrada é o próprio arquivo de saída",
        else => @errorName(err),
    };
}

/// `cat a >> a` cresceria até encher o disco.
fn isOutput(input: Io.File) bool {
    var in: linux.Statx = undefined;
    var out: linux.Statx = undefined;
    const mask: linux.STATX = .{ .TYPE = true, .INO = true, .SIZE = true };
    if (linux.errno(linux.statx(input.handle, "", linux.AT.EMPTY_PATH, mask, &in)) != .SUCCESS) return false;
    if (linux.errno(linux.statx(Io.File.stdout().handle, "", linux.AT.EMPTY_PATH, mask, &out)) != .SUCCESS) return false;
    return linux.S.ISREG(out.mode) and in.size > 0 and in.ino == out.ino and
        in.dev_major == out.dev_major and in.dev_minor == out.dev_minor;
}

fn show(
    init: std.process.Init,
    out: *Io.Writer,
    name: []const u8,
    o: Options,
    mode: Mode,
    state: *State,
) !void {
    const io = init.io;
    const stdin = std.mem.eql(u8, name, "-");
    const file = if (stdin) Io.File.stdin() else try Io.Dir.cwd().openFile(io, name, .{ .allow_directory = false });
    defer if (!stdin) file.close(io);
    if (isOutput(file)) return error.InputIsOutput;

    var buffer: [64 * 1024]u8 = undefined;
    var reader = file.readerStreaming(io, &buffer);
    const in = &reader.interface;
    return copy(init.gpa, in, out, if (stdin) null else name, o, mode, state) catch |err| switch (err) {
        error.ReadFailed => reader.err.?,
        else => err,
    };
}

fn copy(
    gpa: std.mem.Allocator,
    in: *Io.Reader,
    out: *Io.Writer,
    path: ?[]const u8,
    o: Options,
    mode: Mode,
    state: *State,
) !void {
    // Sem nada a acrescentar, os bytes passam intactos.
    if (!mode.decorate and !mode.color and !o.number and !o.number_nonblank and !o.squeeze and !o.visible() and !o.range()) {
        while (true) {
            _ = in.stream(out, .unlimited) catch |err| switch (err) {
                error.EndOfStream => return,
                else => return err,
            };
            // Para `tail -f | zzcat` não ficar preso no buffer.
            try out.flush();
        }
    }

    // Olha o começo sem consumir, com uma leitura só.
    const head = in.peekGreedy(1) catch |err| switch (err) {
        error.EndOfStream => "",
        else => return err,
    };
    const binary = std.mem.findScalar(u8, head, 0) != null;

    if (mode.decorate) {
        // Cada arquivo começa a numeração de novo, como no `bat`.
        state.line_number = 0;
        state.previous_blank = false;
        if (state.shown > 0) try out.writeByte('\n');
        state.shown += 1;
        const dim = if (mode.color) "\x1b[90m" else "";
        const bold = if (mode.color) "\x1b[1m" else "";
        const reset = if (mode.color) "\x1b[0m" else "";
        try out.print("{s}─────┬─{s} {s}", .{ dim, reset, bold });
        try highlight.writeSafe(out, path orelse "entrada padrão");
        try out.print("{s}\n", .{reset});
        if (binary) {
            try out.print("{s}     │{s} (binário: use -p para despejar os bytes)\n", .{ dim, reset });
            return;
        }
    }

    const first_line = head[0 .. std.mem.findScalar(u8, head, '\n') orelse head.len];
    var highlighter: highlight.Highlighter = .{
        .lang = if (mode.color) o.lang orelse highlight.detect(path, first_line) else null,
    };

    var line: Io.Writer.Allocating = .init(gpa);
    defer line.deinit();
    // Com `--lines`, conta dentro de cada arquivo.
    var in_file: u64 = 0;
    while (in_file < o.last) {
        line.clearRetainingCapacity();
        const len = in.streamDelimiterEnding(&line.writer, '\n') catch |err| switch (err) {
            error.WriteFailed => return error.OutOfMemory,
            else => return err,
        };
        const newline = if (in.peekByte()) |_| true else |err| switch (err) {
            error.EndOfStream => false,
            else => return err,
        };
        if (newline) in.toss(1) else if (len == 0) break;
        in_file += 1;
        // Em `cat a b`, um `a` sem `\n` no fim emenda com `b`.
        const starts = state.at_line_start or mode.decorate;
        const text = line.written();
        const blank = starts and newline and text.len == 0;
        state.at_line_start = newline;
        if (o.squeeze and blank and state.previous_blank) continue;
        state.previous_blank = blank;
        // `-b` vence o `-n`.
        const counts = starts and !(o.number_nonblank and blank);
        if (counts) state.line_number += 1;
        if (in_file < o.first) continue;

        if (mode.decorate) {
            const dim = if (mode.color) "\x1b[90m" else "";
            const reset = if (mode.color) "\x1b[0m" else "";
            if (counts) {
                const number = if (o.range()) in_file else state.line_number;
                try out.print("{s}{d: >4} │{s} ", .{ dim, number, reset });
            } else try out.print("{s}     │{s} ", .{ dim, reset });
        } else if ((o.number or o.number_nonblank) and counts) {
            try out.print("{d: >6}\t", .{state.line_number});
        }
        if (o.visible()) {
            // Como o GNU cat: com `-E`, o `\r` de um `\r\n` aparece mesmo sem `-v`.
            const pairs = o.ends and !o.nonprinting;
            if (state.pending_cr) try out.writeAll(if (newline and text.len == 0) "^M" else "\r");
            const cr = pairs and std.mem.endsWith(u8, text, "\r");
            try showBytes(out, if (cr) text[0 .. text.len - 1] else text, o);
            if (cr and newline) try out.writeAll("^M");
            state.pending_cr = cr and !newline;
            if (o.ends and newline) try out.writeByte('$');
        } else if (mode.decorate or mode.color) {
            const cr = mode.decorate and std.mem.endsWith(u8, text, "\r");
            try highlighter.line(out, if (cr) text[0 .. text.len - 1] else text);
            if (mode.color) try out.writeAll("\x1b[0m");
        } else {
            try out.writeAll(text);
        }
        if (newline or mode.decorate) try out.writeByte('\n');
        // Entrada ao vivo aparece na hora.
        if (in.bufferedLen() == 0) try out.flush();
    }
}

/// A notação de `-v` e `-T` do `cat`.
fn showBytes(out: *Io.Writer, text: []const u8, o: Options) Io.Writer.Error!void {
    for (text) |byte| {
        if (byte == '\t') {
            try out.writeAll(if (o.tabs) "^I" else "\t");
            continue;
        }
        if (!o.nonprinting) {
            try out.writeByte(byte);
            continue;
        }
        var b = byte;
        if (b >= 128) {
            try out.writeAll("M-");
            b -= 128;
        }
        if (b < 32 or b == 127) {
            try out.writeAll(&.{ '^', b ^ 0x40 });
        } else try out.writeByte(b);
    }
}

test "argumentos" {
    const gpa = std.testing.allocator;
    var files: std.ArrayList([]const u8) = .empty;
    defer files.deinit(gpa);
    const o = try parseArgs(&.{ "-pn", "a", "-r", "2:5", "--lang=rs", "--", "-b" }, &files, gpa);
    try std.testing.expect(o.plain and o.number);
    try std.testing.expectEqual(2, o.first);
    try std.testing.expectEqual(5, o.last);
    try std.testing.expectEqual(2, files.items.len);
    try std.testing.expectEqualStrings("-b", files.items[1]);
    for ([_][]const []const u8{ &.{"-z"}, &.{"-r"}, &.{ "-r", "5:2" }, &.{ "-r", "0" }, &.{"--lang=nada"}, &.{"--plain=1"} }) |bad| {
        try std.testing.expectError(error.Usage, parseArgs(bad, &files, gpa));
    }
}

test {
    _ = highlight;
}
