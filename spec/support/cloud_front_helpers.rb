module CloudFrontHelpers
  # The headers as Rails receives them. CloudFront connects from a public address,
  # so the address list alone does not tell Rails which address is the visitor's.
  # CloudFront adds the visitor to the list, kamal-proxy adds CloudFront, and Thruster adds kamal-proxy.
  def forwarded_for(visitor_ip, port: 50000)
    {
      "X-Forwarded-For" => "#{visitor_ip}, 192.0.2.10, 172.18.0.2",
      "CloudFront-Viewer-Address" => "#{visitor_ip}:#{port}"
    }
  end
end
