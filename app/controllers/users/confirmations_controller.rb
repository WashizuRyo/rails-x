class Users::ConfirmationsController < Devise::ConfirmationsController
  include MailRateLimiting

  rate_limit_mail only: :create, with: -> { redirect_over_mail_limit_to new_user_confirmation_path }

  # When a user with a pending change enters the current address, Devise sends the mail to the new one.
  # Count the new one too, but give the usual answer so that this page does not show that a change is pending.
  rate_limit **RECIPIENT_LIMIT, only: :create, if: :pending_recipient,
    by: -> { mail_recipient_digest(pending_recipient) },
    with: -> {
      set_flash_message! :notice, :send_paranoid_instructions
      redirect_to after_resending_confirmation_instructions_path_for(resource_name), status: :see_other
    }

  private

  def pending_recipient
    User.find_by(email: mail_recipient)&.unconfirmed_email
  end
end
