class Users::PasswordsController < Devise::PasswordsController
  include MailRateLimiting

  rate_limit_mail only: :create, with: -> {
    redirect_to new_user_password_path, alert: "送信の回数が上限に達しました。しばらくしてからお試しください。", status: :see_other
  }

  private

  # Devise raises an error when "user" is not a hash, such as "user=text".
  def resource_params
    super.is_a?(ActionController::Parameters) ? super : {}
  end
end
