require_relative "reactor"
require_relative "thread_pool"

module RactorServer
  class Server
    DEFAULT_HOST = "0.0.0.0"
    DEFAULT_PORT = 8080
    DEFAULT_MIN_THREADS = 0
    DEFAULT_MAX_THREADS = 5

    def initialize(app, options = {})
      @app = app
      @host = options[:host] || DEFAULT_HOST
      @port = options[:port] || DEFAULT_PORT
      @min_threads = options[:min_threads] || DEFAULT_MIN_THREADS
      @max_threads = options[:max_threads] || DEFAULT_MAX_THREADS
      @running = false
    end

    def run
      @server_socket = TCPServer.new(@host, @port)
      @server_socket.listen(1024)

      puts "RactorServer listening on #{@host}:#{@port}"
      puts "- Threads: #{@min_threads}-#{@max_threads}"

      @reactor_ractor = Reactor.spawn(@server_socket, @port)
      @thread_pool = ThreadPool.new(@min_threads, @max_threads, @app)
      @running = true

      trap("INT") { shutdown }
      trap("TERM") { shutdown }

      @thread_pool << @reactor_ractor.take while @running
    rescue => e
      warn "Server error: #{e.class}: #{e.message}"
      warn e.backtrace.join("\n")
    ensure
      shutdown
    end

    def shutdown
      return unless @running
      @running = false

      puts "\nShutting down..."
      @thread_pool&.shutdown
      @server_socket&.close unless @server_socket&.closed?
      puts "Server stopped"
    end
  end
end
