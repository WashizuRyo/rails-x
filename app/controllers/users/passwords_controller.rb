class Users::PasswordsController < Devise::PasswordsController
  include MailRateLimiting

  rate_limit_mail only: :create, with: -> { redirect_over_mail_limit_to new_user_password_path }
end
