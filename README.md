# zig-toml

A simple TOML configuration file parser for Zig with support for sections, key-value pairs, quoted strings, and comments.

## Features

- Parse TOML configuration files into key-value pairs
- Support for sections with dot-notation keys (e.g., `server.host`)
- Double and single quoted string values
- Unquoted values (numbers, booleans)
- Comments with `#`
- Serialize key-value pairs back to TOML format
- Zero external dependencies

## Installation

Add to your `build.zig.zon`:

```zig
.dependencies = .{
    .toml = .{
        .url = "https://gitlab.com/devnw/zig/toml/-/archive/main/toml-main.tar.gz",
        // .hash = "...",  // Add after first fetch
    },
},
```

Then in your `build.zig`:

```zig
const toml = b.dependency("toml", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("toml", toml.module("toml"));
```

## Usage

### Basic Parsing

```zig
const toml = @import("toml");
const std = @import("std");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const content =
        \\# Server configuration
        \\name = "myapp"
        \\version = "1.0.0"
        \\
        \\[server]
        \\host = "localhost"
        \\port = 8080
        \\
        \\[database]
        \\driver = "postgres"
        \\host = "localhost"
        \\port = 5432
    ;

    var config = try toml.parse(content, allocator);
    defer toml.freeResult(&config, allocator);

    // Access values
    if (config.get("name")) |name| {
        std.debug.print("App: {s}\n", .{name});
    }

    if (config.get("server.host")) |host| {
        std.debug.print("Server host: {s}\n", .{host});
    }

    if (config.get("database.driver")) |driver| {
        std.debug.print("DB driver: {s}\n", .{driver});
    }
}
```

### Serialize to TOML

```zig
var values = std.StringHashMap([]const u8).init(allocator);
defer values.deinit();

try values.put("host", "localhost");
try values.put("port", "8080");

const output = try toml.serialize(values, allocator);
defer allocator.free(output);

std.debug.print("{s}\n", .{output});
// Output:
// host = "localhost"
// port = "8080"
```

## API Reference

### Functions

- `parse(content, allocator) !StringHashMap([]const u8)` - Parse TOML content into key-value pairs
- `serialize(values, allocator) ![]const u8` - Serialize key-value pairs to TOML format
- `freeResult(result, allocator)` - Free a parse result (handles section-prefixed key deallocation)

### Key Format

Keys in sections are automatically prefixed with the section name using dot notation:

```toml
[server]
host = "localhost"
port = 8080
```

Results in:
- `server.host` = `"localhost"`
- `server.port` = `"8080"`

### Supported Value Types

All values are returned as strings. Type conversion is left to the caller:

- Quoted strings: `name = "value"` or `name = 'value'`
- Unquoted values: `port = 8080`, `enabled = true`
- Comments are ignored: `# this is a comment`

## Development

```bash
# Build
make build

# Run tests
make test

# Format code
make fmt

# Check for errors
make check

# Full CI pipeline
make ci
```

## License

MIT License - see LICENSE file for details.
