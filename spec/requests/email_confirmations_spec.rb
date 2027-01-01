require "rails_helper"

RSpec.describe "メールアドレスの確認", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  describe "POST /users" do
    it "登録したアドレスに、日本語の確認メールを送る" do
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

    it "同じ接続元からの11回目の登録では、利用者を作らず、確認メールも送らない" do
      10.times do |n|
        post user_registration_path, params: {
          user: { email: "new-user#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      ActionMailer::Base.deliveries.clear

      expect {
        post user_registration_path, params: {
          user: { email: "new-user10@example.com", password: "password123", password_confirmation: "password123" }
        }
      }.not_to change(User, :count)

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "同じCloudFrontのアドレスを通る利用者でも、接続元ごとに分けて数える" do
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

    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      ActionMailer::Base.deliveries.clear

      delete destroy_user_session_path
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      3.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      3.times do |n|
        post user_registration_path, params: {
          user: { email: "sign-up#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      2.times { |n| post user_confirmation_path, params: { user: { email: "resend#{n}@example.com" } } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      2.times { |n| put user_registration_path, params: { user: { email: "change#{n}@example.com", current_password: "password123" } } }
      ActionMailer::Base.deliveries.clear

      delete destroy_user_session_path
      post user_registration_path, params: {
        user: { email: "another@example.com", password: "password123", password_confirmation: "password123" }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "メールアドレスがない、または形が正しくないリクエストでは、エラーの付いた登録画面を出す" do
      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "POST /users/sign_in" do
    it "リンクを開くまでは、正しいパスワードでもログインできない" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "You have to confirm your email address before continuing."
      )
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "リンクを開いたあとは、ログインできる" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
      expect(url.path).to eq(user_confirmation_path)
      token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
      get user_confirmation_path(confirmation_token: token)

      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
    end

    it "3日を過ぎたリンクを開いても、ログインできない" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      travel 3.days + 1.minute do
        url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
        expect(url.path).to eq(user_confirmation_path)
        token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
        get user_confirmation_path(confirmation_token: token)

        post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

        get edit_user_registration_path
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "GET /users/confirmation" do
    it "リンクを開くと、ログインせずにログイン画面に移る" do
      User.create!(email: "new-user@example.com", password: "password123")

      url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
      expect(url.path).to eq(user_confirmation_path)
      token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
      get user_confirmation_path(confirmation_token: token)

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "Your email address has been successfully confirmed."
      )
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "3日以内のリンクでは確認できる" do
      User.create!(email: "new-user@example.com", password: "password123")

      travel 3.days - 1.minute do
        url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
        expect(url.path).to eq(user_confirmation_path)
        token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
        get user_confirmation_path(confirmation_token: token)
      end

      expect(response).to redirect_to(new_user_session_path)
    end

    it "3日を過ぎたリンクでは確認できず、エラーと一緒に日本語の再送画面を出す" do
      User.create!(email: "new-user@example.com", password: "password123")

      travel 3.days + 1.minute do
        url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
        expect(url.path).to eq(user_confirmation_path)
        token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
        get user_confirmation_path(confirmation_token: token)

        page = response.parsed_body
        expect(page.at_css("[role=alert]").text).to include(
          "Email needs to be confirmed within 3 days, please request a new one"
        )
        expect(page.at_css("h1").text).to eq("確認メールの再送")
        expect(page.at_css("form[action='/users/confirmation'] input[name='user[email]']")["value"]).to eq("new-user@example.com")
      end
    end
  end

  describe "POST /users/confirmation" do
    it "ログイン画面のリンクから再送画面を開き、送り直したリンクで確認できる" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      ActionMailer::Base.deliveries.clear

      travel 3.days + 1.minute do
        get new_user_session_path
        link = response.parsed_body.at_xpath("//a[text()='確認メールが届かない場合']")
        expect(link["href"]).to eq(new_user_confirmation_path)
        get new_user_confirmation_path
        expect(response.parsed_body.at_css("h1").text).to eq("確認メールの再送")
        expect(response.parsed_body.at_css("main form")["action"]).to eq(user_confirmation_path)

        post user_confirmation_path, params: { user: { email: "new-user@example.com" } }
        url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
        expect(url.path).to eq(user_confirmation_path)
        token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
        get user_confirmation_path(confirmation_token: token)
        post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

        get edit_user_registration_path
        expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
      end
    end

    it "未登録、確認済み、未確認のどのアドレスでも、ログイン画面に移って同じ案内を出す" do
      create_confirmed_user(email: "confirmed@example.com")
      post user_registration_path, params: {
        user: { email: "unconfirmed@example.com", password: "password123", password_confirmation: "password123" }
      }

      %w[unknown@example.com confirmed@example.com unconfirmed@example.com].each do |email|
        post user_confirmation_path, params: { user: { email: } }

        expect(response).to redirect_to(new_user_session_path), email
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "If your email address exists in our database, you will receive an email with instructions for how to confirm your email address in a few minutes."
        ), email
      end
    end

    it "同じ宛先への4回目の再送では送らず、再送画面に戻って案内を出す" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      2.times { post user_confirmation_path, params: { user: { email: "new-user@example.com" } } }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "new-user@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "変更を待っているアドレスには、元のアドレスで再送しても、合わせて1時間に3回までしか送らない" do
      create_confirmed_user(email: "old@example.com")
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
      delete destroy_user_session_path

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

    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "target@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      3.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      3.times do |n|
        post user_registration_path, params: {
          user: { email: "sign-up#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      2.times { |n| post user_confirmation_path, params: { user: { email: "resend#{n}@example.com" } } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      2.times { |n| put user_registration_path, params: { user: { email: "change#{n}@example.com", current_password: "password123" } } }
      ActionMailer::Base.deliveries.clear

      post user_confirmation_path, params: { user: { email: "another@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "メールアドレスがない、または形が正しくないリクエストでも、通常の案内を出す" do
      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_confirmation_path, params: params

        expect(response).to redirect_to(new_user_session_path), "params: #{params}"
      end
    end
  end

  describe "PUT /users" do
    before do
      create_confirmed_user(email: "old@example.com")
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
    end

    it "新しいアドレスに確認メールを送り、リンクを開くまで元のアドレスのままにする" do
      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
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

    it "新しいアドレスに届いたリンクを開くと、新しいアドレスに変わる" do
      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
      delete destroy_user_session_path

      url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
      expect(url.path).to eq(user_confirmation_path)
      token = Rack::Utils.parse_query(url.query).fetch("confirmation_token")
      get user_confirmation_path(confirmation_token: token)

      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
      post user_session_path, params: { user: { email: "new@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new@example.com")
    end

    it "アドレスを変えない更新は、送信の回数に数えない" do
      11.times { put user_registration_path, params: { user: { email: " Old@Example.com ", current_password: "password123" } } }
      11.times { put user_registration_path, params: { user: { password: "", current_password: "password123" } } }

      put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
    end

    it "アドレスを空にして4回保存しても、宛先の制限にかけずに通常のエラーを出す" do
      4.times { put user_registration_path, params: { user: { email: " ", current_password: "password123" } } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.at_css("[role=alert]").text).to include("Email can't be blank")
    end

    it "同じアドレスへの4回目の変更は、一緒に送ったパスワードも含めて何も保存しない" do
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
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
      delete destroy_user_session_path
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("old@example.com")
    end

    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      delete destroy_user_session_path
      post user_password_path, params: { user: { email: "target@example.com" } }
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      ActionMailer::Base.deliveries.clear

      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      delete destroy_user_session_path
      3.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      3.times do |n|
        post user_registration_path, params: {
          user: { email: "sign-up#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      2.times { |n| post user_confirmation_path, params: { user: { email: "resend#{n}@example.com" } } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      2.times { |n| put user_registration_path, params: { user: { email: "change#{n}@example.com", current_password: "password123" } } }
      ActionMailer::Base.deliveries.clear

      put user_registration_path, params: { user: { email: "another@example.com", current_password: "password123" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "メールアドレスがない、または形が正しくないリクエストでは、エラーの付いた編集画面を出す" do
      [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ].each do |params|
        put user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "POST /users/password" do
    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      post user_registration_path, params: {
        user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
      }
      post user_confirmation_path, params: { user: { email: "target@example.com" } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
      ActionMailer::Base.deliveries.clear

      delete destroy_user_session_path
      post user_password_path, params: { user: { email: "target@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      3.times { |n| post user_password_path, params: { user: { email: "reset#{n}@example.com" } } }
      3.times do |n|
        post user_registration_path, params: {
          user: { email: "sign-up#{n}@example.com", password: "password123", password_confirmation: "password123" }
        }
      end
      2.times { |n| post user_confirmation_path, params: { user: { email: "resend#{n}@example.com" } } }
      post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
      2.times { |n| put user_registration_path, params: { user: { email: "change#{n}@example.com", current_password: "password123" } } }
      ActionMailer::Base.deliveries.clear

      delete destroy_user_session_path
      post user_password_path, params: { user: { email: "another@example.com" } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end
  end
end
