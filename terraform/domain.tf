locals {
  app_domain = "rails-x.washizu.link"
}

# Route 53 created this zone when the domain was registered.
data "aws_route53_zone" "main" {
  name = "washizu.link"
}

resource "aws_acm_certificate" "rails" {
  # CloudFront only uses certificates from us-east-1.
  provider = aws.us_east_1

  domain_name       = local.app_domain
  validation_method = "DNS"

  # Keep the old one until CloudFront has switched to its replacement.
  lifecycle {
    create_before_destroy = true
  }
}

# ACM also checks this record when it renews the certificate.
resource "aws_route53_record" "certificate_validation" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = one(aws_acm_certificate.rails.domain_validation_options).resource_record_name
  type    = one(aws_acm_certificate.rails.domain_validation_options).resource_record_type
  ttl     = 300
  records = [one(aws_acm_certificate.rails.domain_validation_options).resource_record_value]
}

resource "aws_acm_certificate_validation" "rails" {
  provider = aws.us_east_1

  certificate_arn         = aws_acm_certificate.rails.arn
  validation_record_fqdns = [aws_route53_record.certificate_validation.fqdn]
}

resource "aws_route53_record" "app" {
  for_each = toset(["A", "AAAA"])

  zone_id = data.aws_route53_zone.main.zone_id
  name    = local.app_domain
  type    = each.value

  alias {
    name                   = aws_cloudfront_distribution.rails.domain_name
    zone_id                = aws_cloudfront_distribution.rails.hosted_zone_id
    evaluate_target_health = false
  }
}
