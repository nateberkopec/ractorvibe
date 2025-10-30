Gem::Specification.new do |spec|
  spec.name = "ractor_server"
  spec.version = "0.1.0"
  spec.authors = ["Nate Berkopec"]
  spec.summary = "A multithreaded Rack server with Ractor-based I/O"
  spec.description = "Experimental Rack application server using Ractors for I/O multiplexing"
  spec.required_ruby_version = ">= 3.0.0"
  spec.files = Dir["lib/**/*.rb"]
  spec.require_paths = ["lib"]

  spec.add_dependency "protocol-http1"
  spec.add_dependency "rack"
end
