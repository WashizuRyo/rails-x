require "rails_helper"

RSpec.describe "パスワードの再設定", type: :request do
  let!(:user) { User.create!(email: "user@example.com", password: "password123") }

  before { ActionMailer::Base.deliveries.clear }

  describe "POST /users/password" do
    it "登録済みのメールアドレスに再設定用のメールを送る" do
      post user_password_path, params: { user: { email: user.email } }

      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([ user.email ])
      expect(mail.from).to eq([ "no-reply@rails-x.washizu.link" ])
      expect(mail.subject).to eq("パスワードの再設定")
      expect(mail.html_part.decoded).to include("パスワードを再設定する")
      expect(mail.text_part.decoded).to include("6時間")
    end

    it "登録されていないメールアドレスには送らない" do
      post user_password_path, params: { user: { email: "unknown@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  describe "PUT /users/password" do
    it "メールのリンクから新しいパスワードを設定できる" do
      post user_password_path, params: { user: { email: user.email } }
      url = URI.parse(ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}])
      token = Rack::Utils.parse_query(url.query).fetch("reset_password_token")

      put user_password_path, params: {
        user: {
          reset_password_token: token,
          password: "new-password123",
          password_confirmation: "new-password123"
        }
      }

      expect(url.path).to eq(edit_user_password_path)
      expect(user.reload).to be_valid_password("new-password123")
    end
  end
end
