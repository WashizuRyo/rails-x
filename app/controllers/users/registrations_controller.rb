class Users::RegistrationsController < Devise::RegistrationsController
  include MailRateLimiting

  rate_limit_mail_by_visitor_and_recipient only: :create, with: -> { redirect_over_mail_limit_to new_user_registration_path }
  rate_limit_mail_by_visitor_and_recipient only: :update, if: :changes_email?, with: -> { redirect_over_mail_limit_to edit_user_registration_path }

  private

  def changes_email?
    account_update_params.key?(:email) && mail_recipient != current_user.email
  end
end
