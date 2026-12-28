data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewer"
}

# CloudFront requires an internet gateway on the VPC. Nothing is routed through it,
# so the instance stays unreachable from the internet.
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "rails_from_cloudfront" {
  security_group_id = aws_security_group.rails.id
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  from_port         = 3000
  to_port           = 3000
  ip_protocol       = "tcp"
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

    # Viewers always use HTTPS, but CloudFront connects to Rails over HTTP. Rails needs
    # the original scheme to accept form submissions and to build redirect URLs.
    custom_header {
      name  = "X-Forwarded-Proto"
      value = "https"
    }
  }

  # Pages depend on the signed-in user, so they must never be cached.
  default_cache_behavior {
    target_origin_id         = "rails"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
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
    cloudfront_default_certificate = true
  }
}

output "public_url" {
  value = "https://${aws_cloudfront_distribution.rails.domain_name}"
}
