module UserHelpers
  # Creates a user who can sign in right away, without sending a confirmation mail.
  def create_confirmed_user(email:, password: "password123")
    User.create!(email:, password:, &:skip_confirmation!)
  end
end
