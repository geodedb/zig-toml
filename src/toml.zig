// SPDX-License-Identifier: MIT
// Copyright (c) 2024 DevNW

//! # TOML Parser for Zig
//!
//! A simple TOML configuration file parser with support for sections,
//! key-value pairs, quoted strings, and comments.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

/// Parse TOML content and return key-value pairs
/// Keys in sections are prefixed with the section name (e.g., "server.host")
pub fn parse(content: []const u8, allocator: Allocator) !std.StringHashMap([]const u8) {
    var result = std.StringHashMap([]const u8).init(allocator);
    var current_section: ?[]const u8 = null;

    var lines = mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        const trimmed = mem.trim(u8, line, " \t\r");

        // Skip empty lines and comments
        if (trimmed.len == 0 or trimmed[0] == '#') continue;

        // Section header
        if (trimmed[0] == '[' and trimmed[trimmed.len - 1] == ']') {
            current_section = trimmed[1 .. trimmed.len - 1];
            continue;
        }

        // Key = value
        if (mem.indexOf(u8, trimmed, "=")) |eq_pos| {
            const key = mem.trim(u8, trimmed[0..eq_pos], " \t");
            var value = mem.trim(u8, trimmed[eq_pos + 1 ..], " \t");

            // Remove quotes
            if (value.len >= 2) {
                if ((value[0] == '"' and value[value.len - 1] == '"') or
                    (value[0] == '\'' and value[value.len - 1] == '\''))
                {
                    value = value[1 .. value.len - 1];
                }
            }

            // Build full key with section prefix
            const full_key = if (current_section) |section|
                std.fmt.allocPrint(allocator, "{s}.{s}", .{ section, key }) catch key
            else
                key;

            result.put(full_key, value) catch {};
        }
    }

    return result;
}

/// Serialize key-value pairs to TOML format
pub fn serialize(values: std.StringHashMap([]const u8), allocator: Allocator) ![]const u8 {
    var list: std.ArrayList(u8) = .empty;
    const w = list.writer(allocator);

    var iter = values.iterator();
    while (iter.next()) |entry| {
        try w.print("{s} = \"{s}\"\n", .{ entry.key_ptr.*, entry.value_ptr.* });
    }

    return list.toOwnedSlice(allocator);
}

/// Free a TOML result map that was allocated with parse()
/// This properly frees keys that were allocated for section-prefixed keys
pub fn freeResult(result: *std.StringHashMap([]const u8), allocator: Allocator) void {
    var iter = result.iterator();
    while (iter.next()) |entry| {
        // Keys with "." were allocated via allocPrint
        if (mem.indexOf(u8, entry.key_ptr.*, ".") != null) {
            allocator.free(entry.key_ptr.*);
        }
    }
    result.deinit();
}

// ============================================================================
// Tests
// ============================================================================

fn freeTomlResult(result: *std.StringHashMap([]const u8)) void {
    var iter = result.iterator();
    while (iter.next()) |entry| {
        // Keys with "." were allocated via allocPrint
        if (mem.indexOf(u8, entry.key_ptr.*, ".") != null) {
            std.testing.allocator.free(entry.key_ptr.*);
        }
    }
    result.deinit();
}

test "toml: parse simple key-value pairs" {
    const content =
        \\host = "localhost"
        \\port = 8080
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqualStrings("localhost", result.get("host").?);
    try std.testing.expectEqualStrings("8080", result.get("port").?);
}

test "toml: parse with sections" {
    const content =
        \\[server]
        \\host = "localhost"
        \\port = 8080
        \\
        \\[database]
        \\url = "postgres://localhost/db"
    ;

    var result = try parse(content, std.testing.allocator);
    defer freeTomlResult(&result);

    try std.testing.expectEqualStrings("localhost", result.get("server.host").?);
    try std.testing.expectEqualStrings("8080", result.get("server.port").?);
    try std.testing.expectEqualStrings("postgres://localhost/db", result.get("database.url").?);
}

test "toml: parse double quoted strings" {
    const content =
        \\name = "Hello World"
        \\path = "/usr/local/bin"
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqualStrings("Hello World", result.get("name").?);
    try std.testing.expectEqualStrings("/usr/local/bin", result.get("path").?);
}

test "toml: parse single quoted strings" {
    const content =
        \\name = 'literal string'
        \\path = 'C:\Users\test'
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqualStrings("literal string", result.get("name").?);
    try std.testing.expectEqualStrings("C:\\Users\\test", result.get("path").?);
}

test "toml: parse unquoted values" {
    const content =
        \\port = 8080
        \\timeout = 30
        \\enabled = true
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqualStrings("8080", result.get("port").?);
    try std.testing.expectEqualStrings("30", result.get("timeout").?);
    try std.testing.expectEqualStrings("true", result.get("enabled").?);
}

test "toml: skip comments" {
    const content =
        \\# This is a comment
        \\host = "localhost"
        \\# Another comment
        \\port = 8080
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqual(@as(usize, 2), result.count());
    try std.testing.expectEqualStrings("localhost", result.get("host").?);
    try std.testing.expectEqualStrings("8080", result.get("port").?);
}

test "toml: skip empty lines" {
    const content =
        \\host = "localhost"
        \\
        \\
        \\port = 8080
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqual(@as(usize, 2), result.count());
}

test "toml: parse multiple sections" {
    const content =
        \\[server]
        \\host = "localhost"
        \\
        \\[database]
        \\host = "db.example.com"
        \\
        \\[cache]
        \\host = "redis.example.com"
    ;

    var result = try parse(content, std.testing.allocator);
    defer freeTomlResult(&result);

    try std.testing.expectEqualStrings("localhost", result.get("server.host").?);
    try std.testing.expectEqualStrings("db.example.com", result.get("database.host").?);
    try std.testing.expectEqualStrings("redis.example.com", result.get("cache.host").?);
}

test "toml: parse with whitespace around equals" {
    const content =
        \\host   =   "localhost"
        \\port=8080
        \\name = "test"
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqualStrings("localhost", result.get("host").?);
    try std.testing.expectEqualStrings("8080", result.get("port").?);
    try std.testing.expectEqualStrings("test", result.get("name").?);
}

test "toml: empty content returns empty map" {
    const content = "";

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqual(@as(usize, 0), result.count());
}

test "toml: only comments returns empty map" {
    const content =
        \\# Comment 1
        \\# Comment 2
    ;

    var result = try parse(content, std.testing.allocator);
    defer result.deinit();

    try std.testing.expectEqual(@as(usize, 0), result.count());
}

test "toml: serialize simple values" {
    var values = std.StringHashMap([]const u8).init(std.testing.allocator);
    defer values.deinit();

    try values.put("host", "localhost");
    try values.put("port", "8080");

    const output = try serialize(values, std.testing.allocator);
    defer std.testing.allocator.free(output);

    try std.testing.expect(mem.indexOf(u8, output, "host") != null);
    try std.testing.expect(mem.indexOf(u8, output, "localhost") != null);
    try std.testing.expect(mem.indexOf(u8, output, "port") != null);
    try std.testing.expect(mem.indexOf(u8, output, "8080") != null);
}

test "toml: serialize empty map" {
    var values = std.StringHashMap([]const u8).init(std.testing.allocator);
    defer values.deinit();

    const output = try serialize(values, std.testing.allocator);
    defer std.testing.allocator.free(output);

    try std.testing.expectEqual(@as(usize, 0), output.len);
}

test "toml: parse real-world config" {
    const content =
        \\# Application configuration
        \\name = "myapp"
        \\version = "1.0.0"
        \\
        \\[server]
        \\host = "0.0.0.0"
        \\port = 8080
        \\timeout = 30
        \\
        \\[database]
        \\driver = "postgres"
        \\host = "localhost"
        \\port = 5432
        \\name = "mydb"
        \\user = "admin"
        \\
        \\[logging]
        \\level = "info"
        \\format = "json"
    ;

    var result = try parse(content, std.testing.allocator);
    defer freeTomlResult(&result);

    // Top-level keys
    try std.testing.expectEqualStrings("myapp", result.get("name").?);
    try std.testing.expectEqualStrings("1.0.0", result.get("version").?);

    // Server section
    try std.testing.expectEqualStrings("0.0.0.0", result.get("server.host").?);
    try std.testing.expectEqualStrings("8080", result.get("server.port").?);

    // Database section
    try std.testing.expectEqualStrings("postgres", result.get("database.driver").?);
    try std.testing.expectEqualStrings("5432", result.get("database.port").?);

    // Logging section
    try std.testing.expectEqualStrings("info", result.get("logging.level").?);
    try std.testing.expectEqualStrings("json", result.get("logging.format").?);
}
