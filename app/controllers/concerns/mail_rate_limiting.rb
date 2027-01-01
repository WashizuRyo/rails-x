# Limits requests that send mail to an address given by the visitor.
# Controllers that use this share the same counts.
module MailRateLimiting
  extend ActiveSupport::Concern

  RECIPIENT_LIMIT = { to: 3, within: 1.hour, name: "recipient", scope: "mail" }.freeze

  class_methods do
    def rate_limit_mail(with:, **options)
      # The IP limit comes first so that blocked visitors cannot use up a recipient's count.
      rate_limit to: 10, within: 1.hour, by: :mail_visitor_network, with: with, name: "ip", scope: "mail", **options
      # Visitors who leave the address blank must not share one count.
      # Add this to the caller's "if" instead of letting the caller replace it.
      conditions = [ *options[:if], -> { mail_recipient.present? } ]
      rate_limit **RECIPIENT_LIMIT, by: :mail_recipient_digest, with: with, **options, if: conditions
    end
  end

  private

  def redirect_over_mail_limit_to(path)
    redirect_to path, alert: "送信の回数が上限に達しました。しばらくしてからお試しください。", status: :see_other
  end

  # Devise raises an error when "user" is not a hash, such as "user=text".
  def resource_params
    super.is_a?(ActionController::Parameters) ? super : {}
  end

  # "native" turns an IPv4 address written as IPv6 (::ffff:a.b.c.d) back into IPv4.
  # One IPv6 visitor usually has a whole /64 and can switch between its addresses.
  def mail_visitor_network
    ip = IPAddr.new(request.remote_ip).native
    (ip.ipv6? ? ip.mask(64) : ip).to_s
  end

  # Normalize the address in the same way as Devise.
  def mail_recipient
    resource_params[:email].to_s.downcase.strip
  end

  # The counts are stored in files, so do not leave addresses there.
  # A plain hash could be reversed by hashing likely addresses.
  def mail_recipient_digest(recipient = mail_recipient)
    key = Rails.application.key_generator.generate_key("mail rate limit recipient")
    OpenSSL::HMAC.hexdigest("SHA256", key, recipient)
  end
end
