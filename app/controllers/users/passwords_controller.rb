class Users::PasswordsController < Devise::PasswordsController
  include MailRateLimiting

  rate_limit_mail_by_visitor_and_recipient only: :create, redirect_over_limit_to: :new_user_password_path
end
