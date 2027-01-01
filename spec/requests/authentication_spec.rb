require "rails_helper"

RSpec.describe "認証", type: :request do
  describe "POST /users" do
    it "未ログインのユーザーが登録でき、確認が済むまではログインしていない" do
      expect {
        post user_registration_path, params: {
          user: {
            email: "new-user@example.com",
            password: "password123",
            password_confirmation: "password123"
          }
        }
      }.to change(User, :count).by(1)

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "A message with a confirmation link has been sent to your email address. Please follow the link to activate your account."
      )
      expect(response.body).not_to include("new-user@example.com")
    end
  end

  describe "POST /users/sign_in" do
    it "登録済みのユーザーがログインできる" do
      user = create_confirmed_user(email: "user@example.com")

      post user_session_path, params: {
        user: { email: user.email, password: "password123" }
      }

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.body).to include(user.email)
    end
  end

  describe "DELETE /users/sign_out" do
    it "ログイン済みのユーザーがログアウトできる" do
      user = create_confirmed_user(email: "user@example.com")
      post user_session_path, params: {
        user: { email: user.email, password: "password123" }
      }

      delete destroy_user_session_path

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.body).not_to include(user.email)
      expect(response.body).to include("ログイン")
    end
  end
end
