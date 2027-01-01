# Limits requests that send mail to an address given by the visitor.
# Controllers that use this share the same counts.
module MailRateLimiting
  extend ActiveSupport::Concern

  class_methods do
    def rate_limit_mail(with:, **options)
      # The IP limit comes first so that blocked visitors cannot use up a recipient's count.
      rate_limit to: 10, within: 1.hour, with: with, name: "ip", scope: "mail", **options
      rate_limit to: 3, within: 1.hour, by: :mail_recipient_digest, with: with,
        name: "recipient", scope: "mail", **options
    end
  end

  private

  # The counts are stored in files, so do not leave addresses there.
  # A plain hash could be reversed by hashing likely addresses.
  def mail_recipient_digest
    key = Rails.application.key_generator.generate_key("mail rate limit recipient")
    OpenSSL::HMAC.hexdigest("SHA256", key, resource_params[:email].to_s.downcase.strip)
  end
end
