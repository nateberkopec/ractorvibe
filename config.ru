app = lambda do |env|
  path = env["PATH_INFO"]

  case path
  when "/"
    [200, {"Content-Type" => "text/html"}, ["<h1>Welcome to RactorServer!</h1><p>Try /hello or /slow</p>"]]
  when "/hello"
    [200, {"Content-Type" => "text/plain"}, ["Hello, World!\n"]]
  when "/slow"
    sleep 2
    [200, {"Content-Type" => "text/plain"}, ["This response took 2 seconds\n"]]
  when "/info"
    body = "Request Info:\n"
    body += "Method: #{env['REQUEST_METHOD']}\n"
    body += "Path: #{env['PATH_INFO']}\n"
    body += "Query: #{env['QUERY_STRING']}\n"
    body += "\nHeaders:\n"
    env.each do |key, value|
      body += "  #{key}: #{value}\n" if key.start_with?("HTTP_")
    end
    [200, {"Content-Type" => "text/plain"}, [body]]
  else
    [404, {"Content-Type" => "text/plain"}, ["Not Found\n"]]
  end
end

run app
