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
        "確認メールを送信しました。メールのリンクを開いて、メールアドレスを確認してください。"
      )
      expect(response.body).not_to include("new-user@example.com")
    end

    it "サインアップする人が、形の正しくないアドレスと、短すぎて確認と合わないパスワードを送信すると、サインアップ画面に項目ごとのエラーが画面と同じ項目名で出る" do
      post user_registration_path, params: {
        user: { email: "new-user", password: "short", password_confirmation: "different" }
      }

      page = response.parsed_body
      expect(page.at_css("h1").text).to eq("サインアップ")
      expect(page.at_css("[role=alert] h2").text.strip).to eq("3件のエラーがあります。")
      expect(page.css("[role=alert] li").map(&:text)).to contain_exactly(
        "メールアドレスの形式が正しくありません",
        "パスワードは6文字以上で入力してください",
        "パスワード（確認）が一致しません"
      )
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

    it "登録済みの人がパスワードを間違えても、登録していない人がログインしようとしても、同じエラーが出て、アカウントの有無がわからない" do
      create_confirmed_user(email: "user@example.com")

      %w[user@example.com unknown@example.com].each do |email|
        post user_session_path, params: { user: { email:, password: "wrong-password" } }

        expect(response.parsed_body.at_css("[role=alert]").text).to eq("メールアドレスまたはパスワードが違います。"), email
      end
    end
  end

  describe "GET /users/edit" do
    it "ログインしていない人がアカウント設定を開くと、ログイン画面に移り、ログインかサインアップをするよう案内が出る" do
      get edit_user_registration_path

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("ログインまたはサインアップしてください。")
    end
  end

  describe "PUT /users" do
    it "ログイン中の人が、短すぎて確認と合わない新しいパスワードを、間違えた現在のパスワードで保存しようとすると、アカウント設定に項目ごとのエラーが画面と同じ項目名で出る" do
      create_confirmed_user(email: "user@example.com")
      post user_session_path, params: { user: { email: "user@example.com", password: "password123" } }

      put user_registration_path, params: {
        user: { email: "user@example.com", password: "short", password_confirmation: "different", current_password: "wrong-password" }
      }

      page = response.parsed_body
      expect(page.at_css("h1").text).to eq("アカウントを編集")
      expect(page.css("[role=alert] li").map(&:text)).to contain_exactly(
        "新しいパスワードは6文字以上で入力してください",
        "新しいパスワード（確認）が一致しません",
        "現在のパスワードが違います"
      )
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
