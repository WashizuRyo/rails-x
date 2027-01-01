class Users::PasswordsController < Devise::PasswordsController
  include MailRateLimiting

  rate_limit_mail_by_visitor_and_recipient only: :create, with: -> { redirect_over_mail_limit_to new_user_password_path }
end
