# Makes request.remote_ip return the visitor's address that CloudFront sends.
# CloudFront connects from public addresses, so Rails would otherwise take CloudFront for the visitor.
class CloudFrontViewerAddress
  def initialize(app)
    @app = app
  end

  def call(env)
    address = viewer_address(env["HTTP_CLOUDFRONT_VIEWER_ADDRESS"])
    ActionDispatch::Request.new(env).remote_ip = address if address
    @app.call(env)
  end

  private

  # The header is "address:port". IPv6 addresses have no brackets, so only the last colon starts the port.
  # Returns nil for anything else, which leaves the address that Rails found.
  def viewer_address(header)
    address = header.to_s.rpartition(":").first
    # IPAddr also accepts a range (/8) and a network interface (%eth0).
    IPAddr.new(address).to_s unless address.match?(%r{[/%]})
  rescue IPAddr::Error
    nil
  end
end
