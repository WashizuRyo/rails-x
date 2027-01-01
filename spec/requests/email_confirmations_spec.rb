require "rails_helper"

# The four forms that send mail (sign-up, resend, address change and password reset) share the same limits:
# 3 requests an hour for each address entered, and 10 requests an hour for each visitor.
RSpec.describe "メールアドレスの確認", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  describe "POST /users" do
    it "登録すると、入力したアドレスに日本語の確認メールが届く" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([ "new-user@example.com" ])
      expect(mail.from).to eq([ "no-reply@rails-x.washizu.link" ])
      expect(mail.subject).to eq("メールアドレスの確認")
      expect(mail.html_part.decoded).to include("メールアドレスを確認する")
      expect(mail.text_part.decoded).to include("3日")
    end

    it "再送、アドレスの変更、パスワードの再設定で同じアドレスを1時間に合わせて3回入力したあとは、そのアドレスに登録の確認メールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      sign_out user
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      ActionMailer::Base.deliveries.clear

      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "同じ接続元から登録、再送、アドレスの変更、パスワードの再設定を1時間に合わせて10回したあとは、どのアドレスにも登録の確認メールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "change@example.com", current_password: "password123" } }
      sign_out user
      post user_registration_path, params: {
        user: { email: "sign-up@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "resend@example.com" } }
      7.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      ActionMailer::Base.deliveries.clear

      post user_registration_path, params: {
        user: { email: "another@example.com", password: "password123", password_confirmation: "password123" }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "同じ接続元から1時間に10回登録したあとの11回目の登録では、アカウントを作らない" do
      10.times do |n|
        post user_registration_path, params: {
          user: { email: "new-user#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end

      expect {
        post user_registration_path, params: {
          user: { email: "new-user10@example.com", password: "password123", password_confirmation: "password123" }
        }
      }.not_to change(User, :count)
    end

    # CloudFront is the AWS service that relays every visitor's requests to the app.
    it "ある人が10回登録して上限に達しても、同じCloudFrontのサーバーを通る別の人は登録できる" do
      10.times do |n|
        post user_registration_path, headers: forwarded_for("203.0.113.9"), params: {
          user: { email: "new-user#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      ActionMailer::Base.deliveries.clear

      post user_registration_path, headers: forwarded_for("203.0.113.9"), params: {
        user: { email: "same-visitor@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_registration_path, headers: forwarded_for("203.0.113.10"), params: {
        user: { email: "other-visitor@example.com", password: "password123", password_confirmation: "password123" }
      }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "other-visitor@example.com" ])
    end

    it "登録のリクエストにメールアドレスがない、またはデータの構造が正しくないときは、入力エラーにする" do
      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "GET /users/sign_in" do
    it "ログイン画面に、再送画面へのリンクを出す" do
      get new_user_session_path

      link = response.parsed_body.at_xpath("//a[text()='確認メールが届かない場合']")
      expect(link["href"]).to eq(new_user_confirmation_path)
    end
  end

  describe "POST /users/sign_in" do
    it "登録した人は、確認メールのリンクを開くまで、正しいパスワードでもログインできない" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("You have to confirm your email address before continuing.")
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "登録した人は、確認メールのリンクを開いたあと、ログインできる" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
      get user_confirmation_path

      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
    end

    it "登録した人は、3日の期限を過ぎてから確認メールのリンクを開いても、ログインできない" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      travel 3.days + 1.minute do
        user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
        get user_confirmation_path

        post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

        get edit_user_registration_path
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "GET /users/confirmation" do
    it "確認メールのリンクを開くと、自動ではログインせず、ログイン画面に移る" do
      User.create!(email: "new-user@example.com", password: "password123")

      user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
      get user_confirmation_path

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq("Your email address has been successfully confirmed.")
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "確認メールのリンクを3日以内に開くと、アドレスを確認できる" do
      User.create!(email: "new-user@example.com", password: "password123")

      travel 3.days - 1.minute do
        user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
        get user_confirmation_path
      end

      expect(response).to redirect_to(new_user_session_path)
    end

    it "確認メールのリンクを、3日の期限が過ぎてから開くと、期限切れのエラーが付いた再送画面を出す" do
      User.create!(email: "new-user@example.com", password: "password123")

      travel 3.days + 1.minute do
        user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
        get user_confirmation_path
      end

      page = response.parsed_body
      expect(page.at_css("[role=alert]").text).to include("Email needs to be confirmed within 3 days, please request a new one")
      expect(page.at_css("h1").text).to eq("確認メールの再送")
      expect(page.at_css("form[action='/users/confirmation'] input[name='user[email]']")["value"]).to eq("new-user@example.com")
    end
  end

  describe "GET /users/confirmation/new" do
    it "再送画面に、確認メールを再送するフォームを出す" do
      get new_user_confirmation_path

      expect(response.parsed_body.at_css("h1").text).to eq("確認メールの再送")
      expect(response.parsed_body.at_css("main form")["action"]).to eq(user_confirmation_path)
    end
  end

  describe "POST /users/confirmation" do
    it "最初の確認メールの期限が切れても、再送した確認メールのリンクを開けば、ログインできる" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      ActionMailer::Base.deliveries.clear

      travel 3.days + 1.minute do
        post user_confirmation_path, params: { user: { email: "new-user@example.com" } }

        user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
        get user_confirmation_path
        post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }
        get edit_user_registration_path
        expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
      end
    end

    it "未登録、確認済み、未確認のどのアドレスを入力して再送しても、ログイン画面に移って同じ案内を出す" do
      create_confirmed_user(email: "confirmed@example.com")
      User.create!(email: "unconfirmed@example.com", password: "password123")

      %w[unknown@example.com confirmed@example.com unconfirmed@example.com].each do |email|
        post user_confirmation_path, params: { user: { email: } }

        expect(response).to redirect_to(new_user_session_path), email
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "If your email address exists in our database, you will receive an email with instructions for how to confirm your email address in a few minutes."
        ), email
      end
    end

    it "登録してから1時間以内に2回再送したアドレスには、3回目の再送をしない" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      2.times { post user_confirmation_path, params: { user: { email: "new-user@example.com" } } }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "new-user@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "登録、アドレスの変更、パスワードの再設定で同じアドレスを1時間に合わせて3回入力したあとは、そのアドレスに再送の確認メールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      sign_out user
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "target@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    # While a change is waiting for confirmation, entering the old address sends the mail to the new one.
    it "確認待ちの新しいアドレスに確認メールを1時間に3回送ったあとは、元のアドレスを入力しても再送せず、通常の案内を出す" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
      sign_out user
      2.times { post user_confirmation_path, params: { user: { email: "new@example.com" } } }

      post user_confirmation_path, params: { user: { email: "old@example.com" } }

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq([ [ "new@example.com" ] ] * 3)
      # The visitor must not learn from the answer that the address has a pending change.
      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "If your email address exists in our database, you will receive an email with instructions for how to confirm your email address in a few minutes."
      )
    end

    it "同じ接続元から登録、再送、アドレスの変更、パスワードの再設定を1時間に合わせて10回したあとは、どのアドレスにも再送の確認メールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "change@example.com", current_password: "password123" } }
      sign_out user
      post user_registration_path, params: {
        user: { email: "sign-up@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "resend@example.com" } }
      7.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "sign-up@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "再送のリクエストにメールアドレスがない、またはデータの構造が正しくないときも、通常と同じくログイン画面に移る" do
      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_confirmation_path, params: params

        expect(response).to redirect_to(new_user_session_path), "params: #{params}"
      end
    end
  end

  describe "PUT /users" do
    it "アドレスを変更すると、新しいアドレスに確認メールが届く" do
      sign_in create_confirmed_user(email: "old@example.com")

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
    end

    it "アドレスを変更しても、確認メールのリンクを開くまでは、元のアドレスでしかログインできない" do
      sign_in create_confirmed_user(email: "old@example.com")

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("old@example.com")
      delete destroy_user_session_path
      post user_session_path, params: { user: { email: "new@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("old@example.com")
    end

    it "アドレスを変更して確認メールのリンクを開くと、新しいアドレスでしかログインできなくなる" do
      sign_in create_confirmed_user(email: "old@example.com")

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
      delete destroy_user_session_path
      user_confirmation_path = ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://[^/\s]+(/users/confirmation\?\S+)}, 1]
      get user_confirmation_path

      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
      post user_session_path, params: { user: { email: "new@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new@example.com")
    end

    it "今のアドレスの大文字と小文字や前後の空白だけを変えて、アカウントを11回更新しても、送信の回数に数えず、そのあとアドレスを変更できる" do
      sign_in create_confirmed_user(email: "old@example.com")
      11.times { put user_registration_path, params: { user: { email: " Old@Example.com ", current_password: "password123" } } }

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
    end

    it "アドレスを送らずにアカウントを11回更新しても、送信の回数に数えず、そのあとアドレスを変更できる" do
      sign_in create_confirmed_user(email: "old@example.com")
      11.times { put user_registration_path, params: { user: { password: "", current_password: "password123" } } }

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
    end

    it "アドレスを空にして4回更新しても、上限の案内ではなく、通常の入力エラーを出す" do
      sign_in create_confirmed_user(email: "old@example.com")

      4.times { put user_registration_path, params: { user: { email: " ", current_password: "password123" } } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.at_css("[role=alert]").text).to include("Email can't be blank")
    end

    it "同じアドレスへの変更が1時間に4回目になると、確認メールを送らず、一緒に入力した新しいパスワードも保存しない" do
      sign_in create_confirmed_user(email: "old@example.com")
      3.times { put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } } }
      ActionMailer::Base.deliveries.clear

      put user_registration_path, params: {
        user: {
          email: "new@example.com", current_password: "password123",
          password: "new-password123", password_confirmation: "new-password123"
        }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
      delete destroy_user_session_path
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("old@example.com")
    end

    it "登録、再送、パスワードの再設定で同じアドレスを1時間に合わせて3回入力したあとは、そのアドレスに変更の確認メールを送らない" do
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      ActionMailer::Base.deliveries.clear
      sign_in create_confirmed_user(email: "old@example.com")

      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "同じ接続元から登録、再送、アドレスの変更、パスワードの再設定を1時間に合わせて10回したあとは、どのアドレスにも変更の確認メールを送らない" do
      post user_registration_path, params: {
        user: { email: "sign-up@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "resend@example.com" } }
      7.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      sign_in create_confirmed_user(email: "old@example.com")
      put user_registration_path, params: { user: { email: "change@example.com", current_password: "password123" } }
      ActionMailer::Base.deliveries.clear

      put user_registration_path, params: { user: { email: "another@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "アカウントの更新のリクエストにメールアドレスがない、またはデータの構造が正しくないときは、入力エラーにする" do
      sign_in create_confirmed_user(email: "old@example.com")

      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        put user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "POST /users/password" do
    it "登録、再送、アドレスの変更で同じアドレスを1時間に合わせて3回入力したあとは、そのアドレスにパスワードの再設定のメールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      sign_out user
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      ActionMailer::Base.deliveries.clear

      post user_password_path, params: { user: { email: "target@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end

    it "同じ接続元から登録、再送、アドレスの変更、パスワードの再設定を1時間に合わせて10回したあとは、どのアドレスにもパスワードの再設定のメールを送らない" do
      user = create_confirmed_user(email: "old@example.com")
      sign_in user
      put user_registration_path, params: { user: { email: "change@example.com", current_password: "password123" } }
      sign_out user
      post user_registration_path, params: {
        user: { email: "sign-up@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "resend@example.com" } }
      7.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      ActionMailer::Base.deliveries.clear

      post user_password_path, params: { user: { email: "old@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq("送信の回数が上限に達しました。しばらくしてからお試しください。")
    end
  end
end
