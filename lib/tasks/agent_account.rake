namespace :agent_account do
  desc "Create the AI agent's account or change its password, reading the address and the password from two lines of stdin"
  task reset_password: :environment do
    # Arguments are visible in the process list and in logs, so read both from stdin.
    email, password = $stdin.read.lines(chomp: true).map(&:strip)

    # A typo must not change the password of someone else's account.
    abort "The address must contain +agent@." unless email.to_s.match?(/\+agent@/i)

    user = User.find_or_initialize_by(email: email.downcase)
    # Devise skips validation for nil, which would leave the old password in place.
    user.password = password.to_s
    # Whoever had the old password may have asked to move the account to their own address.
    user.unconfirmed_email = nil
    user.skip_confirmation!
    user.save!

    # Creating an account when one should exist means a typo, or that someone changed its address.
    puts user.previously_new_record? ? "Created the agent account." : "Changed the password of the agent account."
  end
end
