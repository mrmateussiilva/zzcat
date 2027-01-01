//! Realce de sintaxe simples, linha a linha, e escrita segura no terminal.
//! Usa as 16 cores do terminal, então segue o tema dele.
const std = @import("std");
const Writer = std.Io.Writer;

const color = struct {
    const keyword = "35";
    const string = "32";
    const comment = "90";
    const number = "33";
    const name = "34";
    const builtin = "36";
    const removed = "31";
    const heading = "1;34";
};

pub const Lang = struct {
    keywords: []const u8 = "",
    line_comment: []const []const u8 = &.{},
    block: ?[2][]const u8 = null,
    quotes: []const u8 = "\"",
    special: enum { code, markdown, diff } = .code,
    /// `"""` e `'''` atravessam linhas.
    triple: bool = false,
    /// Crase atravessa linhas.
    backtick: bool = false,
    /// `'a` é um tempo de vida, não o começo de um texto.
    lifetimes: bool = false,
    /// `@import` e afins.
    at_builtins: bool = false,
    /// `\\` começa um texto que vai até o fim da linha.
    zig_strings: bool = false,
    /// Caractere que, depois de um nome, o marca como chave.
    key: ?u8 = null,
};

const c_comments: []const []const u8 = &.{"//"};
const hash: []const []const u8 = &.{"#"};
const c_block: [2][]const u8 = .{ "/*", "*/" };

const zig: Lang = .{
    .keywords = "addrspace align allowzero and anyframe anytype asm break callconv catch comptime const continue defer else enum errdefer error export extern false fn for if inline linksection noalias noinline nosuspend null opaque or orelse packed pub resume return struct suspend switch test threadlocal true try undefined union unreachable var volatile while bool void type anyerror noreturn usize isize u8 u16 u32 u64 i8 i16 i32 i64 f32 f64",
    .line_comment = c_comments,
    .quotes = "\"'",
    .at_builtins = true,
    .zig_strings = true,
};
const rust: Lang = .{
    .keywords = "as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while bool char str u8 u16 u32 u64 usize i8 i16 i32 i64 isize f32 f64 String Vec Option Result Some None Ok Err",
    .line_comment = c_comments,
    .block = c_block,
    .quotes = "\"'",
    .lifetimes = true,
};
const c: Lang = .{
    .keywords = "auto bool break case catch char class const constexpr continue default delete do double else enum extern false float for goto if inline int long namespace new nullptr private protected public return short signed sizeof static struct switch template this throw true try typedef typename union unsigned using virtual void volatile while NULL include define ifdef ifndef endif",
    .line_comment = c_comments,
    .block = c_block,
    .quotes = "\"'",
};
const go: Lang = .{
    .keywords = "break case chan const continue default defer else fallthrough false for func go goto if import interface map nil package range return select struct switch true type var string int int64 uint byte rune error bool",
    .line_comment = c_comments,
    .block = c_block,
    .quotes = "\"'",
    .backtick = true,
};
const js: Lang = .{
    .keywords = "any as async await boolean break case catch class const continue debugger default delete do else enum export extends false finally for from function if implements import in instanceof interface let new null number of private protected public readonly return static string super switch this throw true try type typeof undefined var void while yield",
    .line_comment = c_comments,
    .block = c_block,
    .quotes = "\"'",
    .backtick = true,
};
const java: Lang = .{
    .keywords = "abstract boolean break byte case catch char class const continue data default do double else enum extends false final finally float for fun if implements import instanceof int interface long new null object override package private protected public return short static super switch this throw throws true try val var void when while",
    .line_comment = c_comments,
    .block = c_block,
    .quotes = "\"'",
};
const python: Lang = .{
    .keywords = "False None True and as assert async await break class continue def del elif else except finally for from global if import in is lambda match case nonlocal not or pass raise return self try while with yield",
    .line_comment = hash,
    .quotes = "\"'",
    .triple = true,
};
const shell: Lang = .{
    .keywords = "if then elif else fi for while until do done case esac in function return local export readonly source alias unset shift exit set eval exec trap",
    .line_comment = hash,
    .quotes = "\"'",
};
const ruby: Lang = .{
    .keywords = "alias and begin break case class def do else elsif end ensure false for if in module next nil not or redo require rescue retry return self super then true undef unless until when while yield",
    .line_comment = hash,
    .quotes = "\"'",
};
const lua: Lang = .{
    .keywords = "and break do else elseif end false for function goto if in local nil not or repeat return then true until while",
    .line_comment = &.{"--"},
    .quotes = "\"'",
};
const sql: Lang = .{
    .keywords = "select from where insert into update delete create table drop alter join left right inner outer on group by order having limit as and or not null primary key foreign references values set distinct union SELECT FROM WHERE INSERT INTO UPDATE DELETE CREATE TABLE DROP ALTER JOIN LEFT RIGHT INNER OUTER ON GROUP BY ORDER HAVING LIMIT AS AND OR NOT NULL PRIMARY KEY FOREIGN REFERENCES VALUES SET DISTINCT UNION",
    .line_comment = &.{"--"},
    .block = c_block,
    .quotes = "'\"",
};
const json: Lang = .{ .keywords = "true false null", .line_comment = c_comments, .key = ':' };
const yaml: Lang = .{ .keywords = "true false null yes no", .line_comment = hash, .quotes = "\"'", .key = ':' };
const toml: Lang = .{ .keywords = "true false", .line_comment = hash, .quotes = "\"'", .triple = true, .key = '=' };
const ini: Lang = .{ .line_comment = &.{ "#", ";" }, .key = '=' };
const make: Lang = .{ .keywords = "ifeq ifneq ifdef ifndef else endif include export FROM RUN COPY ADD CMD ENTRYPOINT ENV ARG WORKDIR EXPOSE USER VOLUME LABEL", .line_comment = hash, .quotes = "\"'" };
const css: Lang = .{ .block = c_block, .quotes = "\"'", .key = ':' };
const markdown: Lang = .{ .special = .markdown };
const diff: Lang = .{ .special = .diff };

const Alias = struct { names: []const u8, lang: *const Lang };

/// Extensões, nomes de arquivo, intérpretes e valores de `--lang`.
const aliases = [_]Alias{
    .{ .names = "zig zon", .lang = &zig },
    .{ .names = "rs rust", .lang = &rust },
    .{ .names = "c h cc cpp cxx hpp hh c++", .lang = &c },
    .{ .names = "go", .lang = &go },
    .{ .names = "js mjs cjs jsx ts tsx javascript typescript node deno bun", .lang = &js },
    .{ .names = "java kt kts kotlin", .lang = &java },
    .{ .names = "py pyi python python3", .lang = &python },
    .{ .names = "sh bash zsh shell fish dash .zshrc .bashrc .profile .bash_profile .zprofile .zshenv .env", .lang = &shell },
    .{ .names = "rb ruby Gemfile Rakefile", .lang = &ruby },
    .{ .names = "lua", .lang = &lua },
    .{ .names = "sql", .lang = &sql },
    .{ .names = "json jsonc json5", .lang = &json },
    .{ .names = "yaml yml", .lang = &yaml },
    .{ .names = "toml lock", .lang = &toml },
    .{ .names = "ini conf cfg desktop service timer .gitconfig .editorconfig", .lang = &ini },
    .{ .names = "mk make Makefile makefile Dockerfile Containerfile", .lang = &make },
    .{ .names = "css scss", .lang = &css },
    .{ .names = "md markdown", .lang = &markdown },
    .{ .names = "diff patch", .lang = &diff },
};

pub fn byName(name: []const u8) ?*const Lang {
    for (aliases) |alias| {
        if (hasWord(alias.names, name)) return alias.lang;
    }
    return null;
}

/// Pelo nome do arquivo, pela extensão ou pela linha `#!`.
pub fn detect(path: ?[]const u8, first_line: []const u8) ?*const Lang {
    if (path) |p| {
        const base = std.fs.path.basename(p);
        if (byName(base)) |l| return l;
        const ext = std.fs.path.extension(base);
        if (ext.len > 1) if (byName(ext[1..])) |l| return l;
    }
    if (!std.mem.startsWith(u8, first_line, "#!")) return null;
    var words = std.mem.tokenizeAny(u8, first_line[2..], " \t\r\n");
    while (words.next()) |word| {
        // Pula o `env` e as opções dele.
        const program = std.fs.path.basename(word);
        if (std.mem.eql(u8, program, "env") or program[0] == '-') continue;
        return byName(program);
    }
    return null;
}

fn hasWord(list: []const u8, word: []const u8) bool {
    var it = std.mem.tokenizeScalar(u8, list, ' ');
    while (it.next()) |w| if (std.mem.eql(u8, w, word)) return true;
    return false;
}

/// Comprimento de uma sequência de cor `ESC [ ... m` no começo de `text`.
fn sgrLen(text: []const u8) ?usize {
    if (text.len < 3 or text[0] != 0x1b or text[1] != '[') return null;
    var i: usize = 2;
    while (i < text.len) : (i += 1) switch (text[i]) {
        '0'...'9', ';', ':' => {},
        'm' => return i + 1,
        else => return null,
    };
    return null;
}

/// Escreve texto de um arquivo. Cores ANSI passam; qualquer outra sequência de
/// controle aparece como texto, para o arquivo não comandar o terminal.
pub fn writeSafe(w: *Writer, text: []const u8) Writer.Error!void {
    var i: usize = 0;
    while (i < text.len) {
        const byte = text[i];
        if (byte == '\t' or (byte >= 0x20 and byte < 0x7f)) {
            try w.writeByte(byte);
            i += 1;
        } else if (sgrLen(text[i..])) |n| {
            try w.writeAll(text[i..][0..n]);
            i += n;
        } else if (byte < 0x20 or byte == 0x7f) {
            try w.writeAll(&.{ '^', byte ^ 0x40 });
            i += 1;
        } else {
            const len = std.unicode.utf8ByteSequenceLength(byte) catch 0;
            const cp: ?u21 = if (len != 0 and i + len <= text.len)
                std.unicode.utf8Decode(text[i..][0..len]) catch null
            else
                null;
            if (cp != null and cp.? > 0x9f) {
                try w.writeAll(text[i..][0..len]);
                i += len;
            } else {
                try w.writeAll("\u{FFFD}");
                i += if (cp != null) len else 1;
            }
        }
    }
}

pub const Highlighter = struct {
    lang: ?*const Lang,
    /// O que ficou aberto na linha anterior: o texto que fecha.
    open: ?[]const u8 = null,
    open_color: []const u8 = "",

    fn paint(w: *Writer, sgr: []const u8, text: []const u8) Writer.Error!void {
        try w.print("\x1b[{s}m", .{sgr});
        try writeSafe(w, text);
        try w.writeAll("\x1b[0m");
    }

    /// Escreve uma linha, sem o `\n`.
    pub fn line(self: *Highlighter, w: *Writer, text: []const u8) Writer.Error!void {
        const lang = self.lang orelse return writeSafe(w, text);
        // Quem já vem colorido, ou linhas enormes, passam sem realce.
        if (text.len > 16 * 1024 or std.mem.findScalar(u8, text, 0x1b) != null) return writeSafe(w, text);
        switch (lang.special) {
            .code => try self.code(w, lang, text),
            .markdown => try self.markdownLine(w, text),
            .diff => {
                const code_for: ?[]const u8 = if (std.mem.startsWith(u8, text, "@@"))
                    color.builtin
                else if (std.mem.startsWith(u8, text, "+"))
                    color.string
                else if (std.mem.startsWith(u8, text, "-"))
                    color.removed
                else
                    null;
                if (code_for) |k| try paint(w, k, text) else try writeSafe(w, text);
            },
        }
    }

    fn markdownLine(self: *Highlighter, w: *Writer, text: []const u8) Writer.Error!void {
        const trimmed = std.mem.trimStart(u8, text, " ");
        const fence = std.mem.startsWith(u8, trimmed, "```");
        if (self.open != null or fence) {
            if (fence) self.open = if (self.open == null) "```" else null;
            return paint(w, color.string, text);
        }
        if (std.mem.startsWith(u8, text, "#")) return paint(w, color.heading, text);
        if (std.mem.startsWith(u8, trimmed, ">")) return paint(w, color.comment, text);
        var rest = text;
        while (std.mem.findScalar(u8, rest, '`')) |start| {
            const end = std.mem.findScalarPos(u8, rest, start + 1, '`') orelse break;
            try writeSafe(w, rest[0..start]);
            try paint(w, color.builtin, rest[start .. end + 1]);
            rest = rest[end + 1 ..];
        }
        try writeSafe(w, rest);
    }

    /// Índice logo depois de `end`, respeitando `\` de escape.
    fn findClose(text: []const u8, from: usize, end: []const u8) ?usize {
        var i = from;
        while (i < text.len) : (i += 1) {
            if (std.mem.startsWith(u8, text[i..], end)) return i + end.len;
            if (text[i] == '\\' and end[0] != '*') i += 1;
        }
        return null;
    }

    /// Pinta um trecho que pode continuar na próxima linha.
    fn span(self: *Highlighter, w: *Writer, text: []const u8, from: usize, body: usize, end: []const u8, code_for: []const u8) Writer.Error!usize {
        const close = findClose(text, body, end);
        const stop = close orelse text.len;
        try paint(w, code_for, text[from..stop]);
        self.open = if (close == null) end else null;
        self.open_color = code_for;
        return stop;
    }

    fn code(self: *Highlighter, w: *Writer, lang: *const Lang, text: []const u8) Writer.Error!void {
        var i: usize = 0;
        if (self.open) |end| i = try self.span(w, text, 0, 0, end, self.open_color);
        while (i < text.len) {
            const rest = text[i..];
            const byte = text[i];
            if (lang.block) |b| if (std.mem.startsWith(u8, rest, b[0])) {
                i = try self.span(w, text, i, i + b[0].len, b[1], color.comment);
                continue;
            };
            if (commentStarts(lang, text, i)) return paint(w, color.comment, rest);
            if (lang.zig_strings and std.mem.startsWith(u8, rest, "\\\\")) return paint(w, color.string, rest);
            if (lang.triple and (std.mem.startsWith(u8, rest, "\"\"\"") or std.mem.startsWith(u8, rest, "'''"))) {
                i = try self.span(w, text, i, i + 3, if (byte == '"') "\"\"\"" else "'''", color.string);
                continue;
            }
            if (lang.backtick and byte == '`') {
                i = try self.span(w, text, i, i + 1, "`", color.string);
                continue;
            }
            if (std.mem.findScalar(u8, lang.quotes, byte) != null and !isLifetime(lang, rest)) {
                const end: []const u8 = if (byte == '"') "\"" else "'";
                const stop = findClose(text, i + 1, end) orelse text.len;
                const is_key = lang.key != null and followedBy(text, stop, lang.key.?);
                try paint(w, if (is_key) color.name else color.string, text[i..stop]);
                i = stop;
                continue;
            }
            if (isWordByte(byte) or (lang.at_builtins and byte == '@')) {
                var stop = i + 1;
                while (stop < text.len and (isWordByte(text[stop]) or (lang.key != null and text[stop] == '-') or
                    (std.ascii.isDigit(byte) and text[stop] == '.'))) stop += 1;
                const word = text[i..stop];
                const code_for: ?[]const u8 = if (byte == '@')
                    color.builtin
                else if (std.ascii.isDigit(byte))
                    color.number
                else if (hasWord(lang.keywords, word))
                    color.keyword
                else if (lang.key != null and followedBy(text, stop, lang.key.?))
                    color.name
                else if (stop < text.len and text[stop] == '(')
                    color.name
                else
                    null;
                if (code_for) |k| try paint(w, k, word) else try writeSafe(w, word);
                i = stop;
                continue;
            }
            // Um caractere inteiro, para não partir o UTF-8.
            const len = @min(std.unicode.utf8ByteSequenceLength(byte) catch 1, text.len - i);
            try writeSafe(w, text[i..][0..len]);
            i += len;
        }
    }

    fn commentStarts(lang: *const Lang, text: []const u8, i: usize) bool {
        for (lang.line_comment) |mark| {
            if (!std.mem.startsWith(u8, text[i..], mark)) continue;
            // `$#` e `a#b` não são comentários.
            if (mark[0] == '#' and i > 0 and text[i - 1] != ' ' and text[i - 1] != '\t') continue;
            return true;
        }
        return false;
    }

    fn isLifetime(lang: *const Lang, rest: []const u8) bool {
        if (!lang.lifetimes or rest[0] != '\'' or rest.len < 2) return false;
        if (rest[1] == '\\') return false;
        const len = std.unicode.utf8ByteSequenceLength(rest[1]) catch 1;
        return rest.len <= 1 + len or rest[1 + len] != '\'';
    }

    fn followedBy(text: []const u8, from: usize, mark: u8) bool {
        const rest = std.mem.trimStart(u8, text[from..], " \t");
        return rest.len > 0 and rest[0] == mark;
    }

    fn isWordByte(byte: u8) bool {
        return std.ascii.isAlphanumeric(byte) or byte == '_';
    }
};

fn render(lang: []const u8, lines: []const []const u8, out: []u8) ![]const u8 {
    var w: Writer = .fixed(out);
    var h: Highlighter = .{ .lang = byName(lang) };
    for (lines) |l| {
        try h.line(&w, l);
        try w.writeByte('\n');
    }
    return w.buffered();
}

test "realça palavras, textos e comentários de bloco" {
    var buf: [512]u8 = undefined;
    try std.testing.expectEqualStrings(
        "\x1b[35mconst\x1b[0m x = \x1b[32m\"a//b\"\x1b[0m; \x1b[90m// ok\x1b[0m\n",
        try render("zig", &.{"const x = \"a//b\"; // ok"}, &buf),
    );
    try std.testing.expectEqualStrings(
        "\x1b[90m/* a\x1b[0m\n\x1b[90mb */\x1b[0m \x1b[33m1\x1b[0m\n",
        try render("c", &.{ "/* a", "b */ 1" }, &buf),
    );
}

test "não muda o texto, só acrescenta cores" {
    const samples = [_][]const u8{ "fn f<'a>(s: &'a str) -> char { 'x' } // ção", "echo $# ${#x} # fim", "a = \"sem fechar \\", "é = @import('ü')" };
    var buf: [2048]u8 = undefined;
    var plain: [512]u8 = undefined;
    for (aliases) |alias| {
        var names = std.mem.tokenizeScalar(u8, alias.names, ' ');
        const name = names.next().?;
        for (samples) |sample| {
            const out = try render(name, &.{sample}, &buf);
            var n: usize = 0;
            var i: usize = 0;
            while (i < out.len) {
                if (sgrLen(out[i..])) |skip| {
                    i += skip;
                } else {
                    plain[n] = out[i];
                    n += 1;
                    i += 1;
                }
            }
            try std.testing.expectEqualStrings(sample, plain[0 .. n - 1]);
        }
    }
}

test "sequências de controle viram texto e cores passam" {
    var buf: [128]u8 = undefined;
    var w: Writer = .fixed(&buf);
    try writeSafe(&w, "\x1b[31ma\x1b[0m\x1b[2J\x1b]0;x\x07\xff\r");
    try std.testing.expectEqualStrings("\x1b[31ma\x1b[0m^[[2J^[]0;x^G\u{FFFD}^M", w.buffered());
}

test "detecta a linguagem pelo nome e pelo shebang" {
    try std.testing.expectEqual(&zig, detect("a/b/main.zig", "").?);
    try std.testing.expectEqual(&make, detect("Dockerfile", "").?);
    try std.testing.expectEqual(&python, detect(null, "#!/usr/bin/env -S python3 -u").?);
    try std.testing.expect(detect("x.desconhecido", "oi") == null);
}
