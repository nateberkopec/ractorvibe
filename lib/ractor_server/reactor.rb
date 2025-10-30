module RactorServer
  class Reactor
    SELECT_TIMEOUT = 0.1

    def self.spawn(server_socket, server_port)
      Ractor.new(server_socket, server_port) do |sock, port|
        clients = {}

        loop do
          readable = [sock] + clients.keys
          r, _, _ = IO.select(readable, nil, nil, SELECT_TIMEOUT)

          r&.each do |io|
            if io == sock
              begin
                client_io = sock.accept_nonblock
                client_io.sync = true
                clients[client_io] = String.new
              rescue IO::WaitReadable
              end
            else
              begin
                data = io.read_nonblock(16384, exception: false)

                case data
                when :wait_readable
                  next
                when nil
                  io.close unless io.closed?
                  clients.delete(io)
                else
                  clients[io] << data
                  buffer = clients[io]

                  header_end = buffer.index("\r\n\r\n")
                  next unless header_end

                  body_start = header_end + 4
                  body_data = buffer[body_start..]

                  content_length_match = buffer.match(/Content-Length:\s*(\d+)/i)
                  if content_length_match
                    expected_length = content_length_match[1].to_i
                    next if body_data.bytesize < expected_length
                  end

                  lines = buffer.lines
                  method, path, version = lines[0].strip.split(" ", 3)
                  path_info, query_string = path.split("?", 2)

                  env = {
                    "REQUEST_METHOD" => method,
                    "SCRIPT_NAME" => "",
                    "PATH_INFO" => path_info || "/",
                    "QUERY_STRING" => query_string || "",
                    "SERVER_PROTOCOL" => version,
                    "SERVER_PORT" => port.to_s,
                    "rack.version" => [1, 3],
                    "rack.url_scheme" => "http",
                    "rack.input" => body_data,
                    "rack.errors" => $stderr,
                    "rack.multithread" => true,
                    "rack.multiprocess" => false,
                    "rack.run_once" => false,
                    "ractor_server.socket" => io
                  }

                  buffer[0...header_end].lines[1..]&.each do |line|
                    next unless line.include?(":")
                    name, value = line.split(":", 2)
                    next unless value

                    name = name.strip
                    value = value.strip

                    case name.downcase
                    when "content-type"
                      env["CONTENT_TYPE"] = value
                    when "content-length"
                      env["CONTENT_LENGTH"] = value
                    else
                      env["HTTP_" + name.upcase.tr("-", "_")] = value
                    end
                  end

                  env["SERVER_NAME"] = env["HTTP_HOST"]&.split(":")&.first || "localhost"

                  Ractor.yield(env)
                  clients.delete(io)
                end
              rescue => e
                io.close unless io.closed?
                clients.delete(io)
              end
            end
          end
        end
      end
    end
  end
end
