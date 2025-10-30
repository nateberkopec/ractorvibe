# Example of using RactorServer directly (without config.ru)
# For a more standard approach, use: ./exe/ractor_server config.ru

require_relative "lib/ractor_server"

app = lambda do |env|
  [200, {"Content-Type" => "text/plain"}, ["Hello from RactorServer!\n"]]
end

server = RactorServer::Server.new(app, port: 8080, min_threads: 2, max_threads: 10)
server.run
