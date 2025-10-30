module RactorServer
  class ThreadPool
    def initialize(min_threads, max_threads, app)
      @min_threads = min_threads
      @max_threads = max_threads
      @app = app
      @queue = Queue.new
      @workers = []
      @spawned = 0
      @waiting = 0
      @mutex = Mutex.new

      @min_threads.times { spawn_worker }
    end

    def <<(env)
      @queue << env
      @mutex.synchronize do
        spawn_worker if @waiting < @queue.size && @spawned < @max_threads
      end
    end

    def shutdown
      @workers.size.times { @queue << nil }
      @workers.each(&:join)
    end

    private

    def spawn_worker
      @spawned += 1

      @workers << Thread.new do
        loop do
          @mutex.synchronize { @waiting += 1 }
          env = @queue.pop
          @mutex.synchronize { @waiting -= 1 }
          break if env.nil?

          process_request(env)
        rescue => e
          warn "Error: #{e.class}: #{e.message}"
          env["ractor_server.socket"].close rescue nil
        end
      end
    end

    def process_request(env)
      env["rack.input"] = StringIO.new(env["rack.input"])

      status, headers, body = @app.call(env)

      body_content = String.new
      body.each { |chunk| body_content << chunk }
      body.close if body.respond_to?(:close)

      headers["Content-Length"] ||= body_content.bytesize.to_s

      response = "HTTP/1.1 #{status} #{status_text(status)}\r\n"
      headers.each { |name, value| response << "#{name}: #{value}\r\n" }
      response << "\r\n#{body_content}"

      socket = env["ractor_server.socket"]
      socket.write(response)
      socket.close
    end

    def status_text(status)
      {
        200 => "OK", 201 => "Created", 204 => "No Content",
        301 => "Moved Permanently", 302 => "Found", 304 => "Not Modified",
        400 => "Bad Request", 401 => "Unauthorized", 403 => "Forbidden", 404 => "Not Found",
        500 => "Internal Server Error", 502 => "Bad Gateway", 503 => "Service Unavailable"
      }[status] || "Unknown"
    end
  end
end
