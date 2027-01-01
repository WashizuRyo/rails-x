data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

# Adds CloudFront-Viewer-Address, which is meant for the app to read as the visitor's IP.
# Without this policy, visitors may be able to forge it, so the app must stop reading it first.
# After any change, check in production which IP the mail rate limit counts.
data "aws_cloudfront_origin_request_policy" "all_viewer_and_cloudfront_headers" {
  name = "Managed-AllViewerAndCloudFrontHeaders-2022-06"
}

resource "aws_cloudfront_vpc_origin" "rails" {
  vpc_origin_endpoint_config {
    name                   = "rails-x"
    arn                    = aws_instance.rails.arn
    http_port              = 3000
    https_port             = 443
    origin_protocol_policy = "http-only"

    origin_ssl_protocols {
      items    = ["TLSv1.2"]
      quantity = 1
    }
  }

  depends_on = [aws_internet_gateway.main]
}

resource "aws_cloudfront_distribution" "rails" {
  enabled         = true
  comment         = "Rails X"
  aliases         = [local.app_domain]
  is_ipv6_enabled = true
  http_version    = "http2and3"
  # Includes Japan, unlike PriceClass_100.
  price_class = "PriceClass_200"

  origin {
    origin_id   = "rails"
    domain_name = aws_instance.rails.private_dns

    vpc_origin_config {
      vpc_origin_id = aws_cloudfront_vpc_origin.rails.id
    }
  }

  # Pages depend on the signed-in user, so they must never be cached.
  default_cache_behavior {
    target_origin_id         = "rails"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_and_cloudfront_headers.id
  }

  # Asset file names contain a digest, so they can be cached for a long time.
  ordered_cache_behavior {
    path_pattern           = "/assets/*"
    target_origin_id       = "rails"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
    compress               = true
  }

  # Sign-up is open to anyone, so limit exposure to Japan for now.
  restrictions {
    geo_restriction {
      restriction_type = "whitelist"
      locations        = ["JP"]
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.rails.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}
