class Users::ConfirmationsController < Devise::ConfirmationsController
  include MailRateLimiting

  rate_limit_mail only: :create, with: -> { redirect_over_mail_limit_to new_user_confirmation_path }
end
