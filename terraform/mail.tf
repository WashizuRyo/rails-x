locals {
  mail_domain      = "rails-x.washizu.link"
  mail_from_domain = "bounce.${local.mail_domain}"
}

# Route 53 created this zone when the domain was registered.
data "aws_route53_zone" "main" {
  name = "washizu.link"
}

resource "aws_sesv2_email_identity" "rails" {
  email_identity = local.mail_domain
}

resource "aws_route53_record" "ses_dkim" {
  count = 3

  zone_id = data.aws_route53_zone.main.zone_id
  name    = "${aws_sesv2_email_identity.rails.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${local.mail_domain}"
  type    = "CNAME"
  ttl     = 300
  records = ["${aws_sesv2_email_identity.rails.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com"]
}

# Bounces go to SES through this subdomain, which also lets SPF pass for our own domain.
resource "aws_sesv2_email_identity_mail_from_attributes" "rails" {
  email_identity   = aws_sesv2_email_identity.rails.email_identity
  mail_from_domain = local.mail_from_domain

  depends_on = [aws_route53_record.mail_from_mx, aws_route53_record.mail_from_spf]
}

resource "aws_route53_record" "mail_from_mx" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = local.mail_from_domain
  type    = "MX"
  ttl     = 300
  records = ["10 feedback-smtp.ap-northeast-1.amazonses.com"]
}

resource "aws_route53_record" "mail_from_spf" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = local.mail_from_domain
  type    = "TXT"
  ttl     = 300
  records = ["v=spf1 include:amazonses.com ~all"]
}

# Monitoring only: receivers do not reject mail that fails authentication.
resource "aws_route53_record" "dmarc" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "_dmarc.${local.mail_domain}"
  type    = "TXT"
  ttl     = 300
  records = ["v=DMARC1; p=none;"]
}

resource "aws_iam_role_policy" "rails_send_mail" {
  name = "send-mail-with-ses"
  role = aws_iam_role.rails.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["ses:SendEmail", "ses:SendRawEmail"]
      # While the account is in the SES sandbox, SES also authorizes the recipient's identity.
      Resource  = "arn:aws:ses:ap-northeast-1:${var.aws_account_id}:identity/*"
      Condition = { StringEquals = { "ses:FromAddress" = "no-reply@${local.mail_domain}" } }
    }]
  })
}
