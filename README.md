# RactorServer

A small-scale multithreaded Rack application server with a Ractor-based I/O reactor, inspired by Puma.

## Architecture

RactorServer explores using Ruby's experimental Ractor feature for I/O multiplexing instead of traditional event libraries like nio4r. The design separates I/O concerns from application logic:

```
┌─────────────────────────────────┐
│  Ractor - I/O & Protocol Layer  │
│  - Accept connections           │
│  - Buffer HTTP requests         │
│  - Parse into Rack env          │
│  - Non-blocking I/O             │
└────────────┬────────────────────┘
             │ Rack env hash
             ▼
┌─────────────────────────────────┐
│  ThreadPool - Application Layer │
│  - Receive Rack env             │
│  - Call Rack app                │
│  - Build HTTP response          │
│  - Write to socket              │
└─────────────────────────────────┘
```

### Key Design Decisions

**Ractor handles all I/O work:**
- Accepts TCP connections via `IO.select`
- Reads and buffers complete HTTP requests
- Parses HTTP into Rack environment hashes
- Yields complete Rack envs to the main thread

**ThreadPool handles application work:**
- Receives Rack env (with `rack.input` containing the socket IO)
- Invokes `@app.call(env)`
- Builds HTTP/1.1 response with proper headers
- Writes response and closes connection

**No shared state between Ractor and threads:**
- Ractor yields Rack env hashes with copyable data (Strings, not StringIO)
- Socket IO objects are passed via `ractor_server.socket` (IO objects are shareable)
- Request body is sent as String and wrapped in StringIO by ThreadPool
- Clean separation of protocol parsing from application logic

## Differences from Puma

**Puma:**
- Main thread accepts connections via `IO.select`
- Reactor thread (using nio4r) monitors sockets for readiness
- ThreadPool workers process complete requests
- C extension for HTTP parsing (Ragel-based)

**RactorServer:**
- Ractor accepts connections AND monitors sockets
- All I/O multiplexing happens inside the Ractor
- ThreadPool workers only do application processing
- Pure Ruby HTTP parsing (simple string operations)

## Usage

### Using the executable (recommended)

Create a `config.ru` file:

```ruby
app = lambda do |env|
  case env["PATH_INFO"]
  when "/"
    [200, {"Content-Type" => "text/html"}, ["<h1>Hello from RactorServer!</h1>"]]
  when "/hello"
    [200, {"Content-Type" => "text/plain"}, ["Hello, World!\n"]]
  else
    [404, {"Content-Type" => "text/plain"}, ["Not Found\n"]]
  end
end

run app
```

Start the server:

```fish
./exe/ractor_server config.ru
```

With options:

```fish
./exe/ractor_server config.ru -p 3000 -t 5:20 -h 127.0.0.1
```

Test it:

```fish
curl http://localhost:8080/hello
```

### Using the library directly

```ruby
require_relative "lib/ractor_server"

app = lambda do |env|
  [200, {"Content-Type" => "text/plain"}, ["Hello!\n"]]
end

server = RactorServer::Server.new(app, port: 8080, min_threads: 2, max_threads: 10)
server.run
```

## Configuration Options

- `host` - Host to bind (default: "0.0.0.0")
- `port` - Port to listen on (default: 8080)
- `min_threads` - Minimum worker threads (default: 0)
- `max_threads` - Maximum worker threads (default: 5)

## Rack Compliance

RactorServer implements the Rack specification:

- Provides all required CGI-like environment variables
- `REQUEST_METHOD`, `PATH_INFO`, `QUERY_STRING`, `SERVER_PROTOCOL`, etc.
- `rack.version` [1, 3]
- `rack.url_scheme` ("http")
- `rack.input` (IO object for request body)
- `rack.errors` ($stderr)
- `rack.multithread` (true)

HTTP headers are prefixed with `HTTP_` (e.g., `HTTP_HOST`, `HTTP_USER_AGENT`)

Special handling for `CONTENT_TYPE` and `CONTENT_LENGTH` (not prefixed with `HTTP_`)

## Implementation Details

### Reactor (lib/ractor_server/reactor.rb)

The Reactor runs inside a Ractor and handles all socket I/O:

1. Uses `IO.select` to monitor server socket + client sockets
2. Accepts new connections non-blocking
3. Reads data into per-client buffers
4. Detects complete requests (headers end with `\r\n\r\n`, body complete per Content-Length)
5. Parses HTTP into Rack env hash
6. Stores request body as a plain String at `rack.input` (not StringIO - see below)
7. Stores socket IO object at `ractor_server.socket`
8. Yields env to main thread via `Ractor.yield`

The Ractor runs in an infinite loop with a 0.1s select timeout.

**Important:** The Reactor sends the request body as a plain String, not a StringIO, because StringIO objects cannot be shared between Ractors. The ThreadPool wraps it in a StringIO before calling the Rack app.

### ThreadPool (lib/ractor_server/thread_pool.rb)

Worker threads process Rack applications:

1. Pulls Rack env from queue
2. Wraps `env['rack.input']` String in a StringIO for Rack compliance
3. Calls `@app.call(env)` to get `[status, headers, body]`
4. Consumes body enumerable into string
5. Adds Content-Length header
6. Builds HTTP/1.1 response
7. Writes response to `env['ractor_server.socket']`
8. Closes socket

ThreadPool auto-scales between min and max threads based on queue depth.

### Server (lib/ractor_server/server.rb)

The orchestrator manages lifecycle:

1. Creates TCP server socket
2. Spawns Ractor with server socket
3. Creates ThreadPool
4. Loops calling `@reactor_ractor.take` to receive Rack envs
5. Pushes envs to ThreadPool queue
6. Handles INT/TERM signals for graceful shutdown

## Limitations

- HTTP/1.1 only (no HTTP/2, no WebSockets)
- No keep-alive connection reuse
- Simple HTTP parsing (not production-grade)
- Ractor is experimental in Ruby (warnings expected)
- No SSL/TLS support
- No request timeout handling
- Limited error recovery

## Requirements

- Ruby 3.0+ (Ractor support)
- Rack gem

## Running Tests

```fish
bundle exec rake test
```

## License

Experimental code for learning purposes.
