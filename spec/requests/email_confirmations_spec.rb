require "rails_helper"

RSpec.describe "メールアドレスの確認", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  describe "POST /users" do
    it "登録したアドレスに、日本語の確認メールを送る" do
      sign_up("new-user@example.com")

      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([ "new-user@example.com" ])
      expect(mail.from).to eq([ "no-reply@rails-x.washizu.link" ])
      expect(mail.subject).to eq("メールアドレスの確認")
      expect(mail.html_part.decoded).to include("メールアドレスを確認する")
      expect(mail.text_part.decoded).to include("3日")
    end

    it "同じ接続元からの11回目の登録では、利用者を作らず、確認メールも送らない" do
      10.times { |n| sign_up("new-user#{n}@example.com") }
      ActionMailer::Base.deliveries.clear

      expect { sign_up("new-user10@example.com") }.not_to change(User, :count)

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      expect_limit_message
    end

    it "同じCloudFrontのアドレスを通る利用者でも、接続元ごとに分けて数える" do
      10.times { |n| sign_up("new-user#{n}@example.com", headers: forwarded_for("203.0.113.9")) }
      ActionMailer::Base.deliveries.clear

      sign_up("same-visitor@example.com", headers: forwarded_for("203.0.113.9"))
      sign_up("other-visitor@example.com", headers: forwarded_for("203.0.113.10"))

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "other-visitor@example.com" ])
    end

    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      request_password_reset("target@example.com")
      resend_confirmation("target@example.com")
      log_in_and_change_email("target@example.com")
      ActionMailer::Base.deliveries.clear

      sign_up("target@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      expect_limit_message
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      use_up_visitor_limit

      sign_up("another@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_registration_path)
      expect_limit_message
    end

    it "メールアドレスがない、または形が正しくないリクエストでは、エラーの付いた登録画面を出す" do
      malformed_params.each do |params|
        post user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "POST /users/sign_in" do
    it "リンクを開くまでは、正しいパスワードでもログインできない" do
      sign_up("new-user@example.com")

      log_in("new-user@example.com")

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "You have to confirm your email address before continuing."
      )
      expect(signed_in_email).to be_nil
    end
  end

  describe "GET /users/confirmation" do
    it "リンクを開くと、ログインせずにログイン画面に移り、そこからログインできる" do
      sign_up("new-user@example.com")

      get user_confirmation_path(confirmation_token:)

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "Your email address has been successfully confirmed."
      )
      expect(signed_in_email).to be_nil

      log_in("new-user@example.com")

      expect(signed_in_email).to eq("new-user@example.com")
    end

    it "3日以内のリンクでは確認できる" do
      sign_up("new-user@example.com")

      travel 3.days - 1.minute do
        get user_confirmation_path(confirmation_token:)
      end

      expect(response).to redirect_to(new_user_session_path)
    end

    it "3日を過ぎたリンクでは確認できず、エラーと一緒に日本語の再送画面を出す" do
      sign_up("new-user@example.com")

      travel 3.days + 1.minute do
        get user_confirmation_path(confirmation_token:)

        page = response.parsed_body
        expect(page.at_css("[role=alert]").text).to include(
          "Email needs to be confirmed within 3 days, please request a new one"
        )
        expect(page.at_css("h1").text).to eq("確認メールの再送")
        expect(page.at_css("form[action='/users/confirmation'] input[name='user[email]']")["value"]).to eq("new-user@example.com")

        log_in("new-user@example.com")
        expect(signed_in_email).to be_nil
      end
    end
  end

  describe "POST /users/confirmation" do
    it "ログイン画面のリンクから再送画面を開き、送り直したリンクで確認できる" do
      sign_up("new-user@example.com")
      ActionMailer::Base.deliveries.clear

      travel 3.days + 1.minute do
        get new_user_session_path
        link = response.parsed_body.at_xpath("//a[text()='確認メールが届かない場合']")
        expect(link["href"]).to eq(new_user_confirmation_path)
        get new_user_confirmation_path
        expect(response.parsed_body.at_css("h1").text).to eq("確認メールの再送")
        expect(response.parsed_body.at_css("main form")["action"]).to eq(user_confirmation_path)

        resend_confirmation("new-user@example.com")
        get user_confirmation_path(confirmation_token:)
        log_in("new-user@example.com")

        expect(signed_in_email).to eq("new-user@example.com")
      end
    end

    it "未登録、確認済み、未確認のどのアドレスでも、ログイン画面に移って同じ案内を出す" do
      create_confirmed_user(email: "confirmed@example.com")
      sign_up("unconfirmed@example.com")

      %w[unknown@example.com confirmed@example.com unconfirmed@example.com].each do |email|
        resend_confirmation(email)

        expect(response).to redirect_to(new_user_session_path), email
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "If your email address exists in our database, you will receive an email with instructions for how to confirm your email address in a few minutes."
        ), email
      end
    end

    it "同じ宛先への4回目の再送では送らず、再送画面に戻って案内を出す" do
      sign_up("new-user@example.com")
      2.times { resend_confirmation("new-user@example.com") }
      ActionMailer::Base.deliveries.clear

      resend_confirmation("new-user@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      expect_limit_message
    end

    it "変更を待っているアドレスには、元のアドレスで再送しても、合わせて1時間に3回までしか送らない" do
      create_confirmed_user(email: "old@example.com")
      log_in_and_change_email("new@example.com")
      delete destroy_user_session_path

      2.times { resend_confirmation("new@example.com") }
      resend_confirmation("old@example.com")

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
      request_password_reset("target@example.com")
      sign_up("target@example.com")
      log_in_and_change_email("target@example.com")
      ActionMailer::Base.deliveries.clear

      resend_confirmation("target@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      expect_limit_message
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      use_up_visitor_limit

      resend_confirmation("another@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_confirmation_path)
      expect_limit_message
    end

    it "メールアドレスがない、または形が正しくないリクエストでも、通常の案内を出す" do
      malformed_params.each do |params|
        post user_confirmation_path, params: params

        expect(response).to redirect_to(new_user_session_path), "params: #{params}"
      end
    end
  end

  describe "PUT /users" do
    before do
      create_confirmed_user(email: "old@example.com")
      log_in("old@example.com")
    end

    it "新しいアドレスに確認メールを送り、リンクを開くまで元のアドレスのままにする" do
      change_email("new@example.com")

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
      expect(signed_in_email).to eq("old@example.com")

      delete destroy_user_session_path
      log_in("new@example.com")
      expect(signed_in_email).to be_nil
      log_in("old@example.com")
      expect(signed_in_email).to eq("old@example.com")
    end

    it "新しいアドレスに届いたリンクを開くと、新しいアドレスに変わる" do
      change_email("new@example.com")
      delete destroy_user_session_path

      get user_confirmation_path(confirmation_token:)

      log_in("old@example.com")
      expect(signed_in_email).to be_nil
      log_in("new@example.com")
      expect(signed_in_email).to eq("new@example.com")
    end

    it "アドレスを変えない更新は、送信の回数に数えない" do
      11.times { change_email(" Old@Example.com ") }
      11.times { put user_registration_path, params: { user: { password: "", current_password: "password123" } } }

      change_email("new@example.com")

      expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
    end

    it "アドレスを空にして4回保存しても、宛先の制限にかけずに通常のエラーを出す" do
      4.times { change_email(" ") }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.at_css("[role=alert]").text).to include("Email can't be blank")
    end

    it "同じアドレスへの4回目の変更は、一緒に送ったパスワードも含めて何も保存しない" do
      3.times { change_email("new@example.com") }
      ActionMailer::Base.deliveries.clear

      put user_registration_path, params: {
        user: {
          email: "new@example.com", current_password: "password123",
          password: "new-password123", password_confirmation: "new-password123"
        }
      }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      expect_limit_message
      delete destroy_user_session_path
      log_in("old@example.com")
      expect(signed_in_email).to eq("old@example.com")
    end

    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      request_password_reset("target@example.com")
      sign_up("target@example.com")
      resend_confirmation("target@example.com")
      ActionMailer::Base.deliveries.clear

      log_in_and_change_email("target@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      expect_limit_message
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      use_up_visitor_limit

      log_in_and_change_email("another@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(edit_user_registration_path)
      expect_limit_message
    end

    it "メールアドレスがない、または形が正しくないリクエストでは、エラーの付いた編集画面を出す" do
      malformed_params.each do |params|
        put user_registration_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "params: #{params}"
      end
    end
  end

  describe "POST /users/password" do
    it "ほかの3つの操作で、同じ宛先に1回ずつ送ったあとは、同じ宛先には送らず、案内を出す" do
      create_confirmed_user(email: "old@example.com")
      sign_up("target@example.com")
      resend_confirmation("target@example.com")
      log_in_and_change_email("target@example.com")
      ActionMailer::Base.deliveries.clear

      request_password_reset("target@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      expect_limit_message
    end

    it "4つの操作を合わせて、同じ接続元から10回送ったあとは、別の宛先にも送らず、案内を出す" do
      use_up_visitor_limit

      request_password_reset("another@example.com")

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      expect_limit_message
    end
  end

  def malformed_params
    [ {}, { user: "text" }, { user: { email: [ "a@example.com" ] } }, { user: { email: { a: "b" } } } ]
  end

  def use_up_visitor_limit
    create_confirmed_user(email: "old@example.com") unless User.exists?(email: "old@example.com")
    3.times { |n| request_password_reset("reset#{n}@example.com") }
    3.times { |n| sign_up("sign-up#{n}@example.com") }
    2.times { |n| resend_confirmation("resend#{n}@example.com") }
    2.times { |n| log_in_and_change_email("change#{n}@example.com") }
    ActionMailer::Base.deliveries.clear
  end

  def sign_up(email, headers: {})
    delete destroy_user_session_path
    post user_registration_path, headers:, params: {
      user: { email:, password: "password123", password_confirmation: "password123" }
    }
  end

  def log_in(email)
    post user_session_path, params: { user: { email:, password: "password123" } }
  end

  def resend_confirmation(email)
    post user_confirmation_path, params: { user: { email: } }
  end

  def request_password_reset(email)
    delete destroy_user_session_path
    post user_password_path, params: { user: { email: } }
  end

  def log_in_and_change_email(email)
    log_in("old@example.com")
    change_email(email)
  end

  def change_email(email)
    put user_registration_path, params: { user: { email:, current_password: "password123" } }
  end

  # The account page shows the address of the signed-in user, and redirects everyone else.
  def signed_in_email
    get edit_user_registration_path
    response.parsed_body.at_css("input[name='user[email]']")&.[]("value")
  end

  def expect_limit_message
    follow_redirect!
    expect(response.parsed_body.at_css("[role=alert]").text).to eq(
      "送信の回数が上限に達しました。しばらくしてからお試しください。"
    )
  end

  # Takes the token from the link in the latest mail, after checking where the link goes.
  def confirmation_token
    url = URI.parse(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+}])
    expect(url.path).to eq(user_confirmation_path)
    Rack::Utils.parse_query(url.query).fetch("confirmation_token")
  end
end
