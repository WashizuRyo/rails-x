require "rails_helper"

RSpec.describe "/users", type: :request do
  it "未ログインのユーザーが登録できる" do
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
    expect(response.body).to include("new-user@example.com")
  end
end

RSpec.describe "/users/sign_in", type: :request do
  it "登録済みのユーザーがログインできる" do
    user = User.create!(email: "user@example.com", password: "password123")

    post user_session_path, params: {
      user: { email: user.email, password: "password123" }
    }

    expect(response).to redirect_to(root_path)
    follow_redirect!
    expect(response.body).to include(user.email)
  end
end

RSpec.describe "/users/sign_out", type: :request do
  it "ログイン済みのユーザーがログアウトできる" do
    user = User.create!(email: "user@example.com", password: "password123")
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
