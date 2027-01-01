require "rails_helper"

RSpec.describe "パスワードの再設定", type: :request do
  let!(:user) { User.create!(email: "user@example.com", password: "password123") }

  include ActiveSupport::Testing::TimeHelpers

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

    it "登録済みのメールアドレスでも、ログイン画面に移って同じ案内を出す" do
      post user_password_path, params: { user: { email: user.email } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "If your email address exists in our database, you will receive a password recovery link at your email address in a few minutes."
      )
    end

    it "未登録のメールアドレスでも、ログイン画面に移って同じ案内を出す" do
      post user_password_path, params: { user: { email: "unknown@example.com" } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "If your email address exists in our database, you will receive a password recovery link at your email address in a few minutes."
      )
    end

    it "メールアドレスがない、または形が正しくないリクエストでもエラーにしない" do
      [ {}, { user: "text" }, { user: { email: [ user.email ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_password_path, params: params

        expect(response).to redirect_to(new_user_session_path), "params: #{params}"
      end
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    context "同じ宛先に1時間に3回送ったあと" do
      before do
        3.times { post user_password_path, params: { user: { email: user.email } } }
        ActionMailer::Base.deliveries.clear
      end

      it "4回目は送らず、入力画面に戻って案内を出す" do
        post user_password_path, params: { user: { email: user.email } }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=alert]").text).to eq(
          "送信の回数が上限に達しました。しばらくしてからお試しください。"
        )
      end

      it "大文字と小文字、前後の空白だけが違うアドレスも、同じ宛先として数える" do
        post user_password_path, params: { user: { email: " User@Example.COM " } }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
      end

      it "別の宛先には送る" do
        other_user = User.create!(email: "other@example.com", password: "password123")

        post user_password_path, params: { user: { email: other_user.email } }

        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "other@example.com" ])
      end

      it "1時間たつと、同じ宛先にまた送る" do
        travel 1.hour + 1.second do
          post user_password_path, params: { user: { email: user.email } }
        end

        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "user@example.com" ])
      end
    end

    context "未登録の宛先に1時間に3回送ったあと" do
      before { 3.times { post user_password_path, params: { user: { email: "unknown@example.com" } } } }

      it "4回目は、登録済みの宛先と同じ案内を出す" do
        post user_password_path, params: { user: { email: "unknown@example.com" } }

        expect(response).to redirect_to(new_user_password_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=alert]").text).to eq(
          "送信の回数が上限に達しました。しばらくしてからお試しください。"
        )
      end
    end

    context "メールアドレスを空のまま1時間に3回送信したあと" do
      before { 3.times { post user_password_path, params: { user: { email: "" } } } }

      it "4回目も、宛先の制限にかけずに通常の案内を出す" do
        post user_password_path, params: { user: { email: " " } }

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "同じ接続元から1時間に10回、別々の宛先に送ったあと" do
      before do
        10.times { |n| post user_password_path, params: { user: { email: "unknown#{n}@example.com" } } }
      end

      it "11回目は宛先を変えても送らず、入力画面に戻って案内を出す" do
        post user_password_path, params: { user: { email: user.email } }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=alert]").text).to eq(
          "送信の回数が上限に達しました。しばらくしてからお試しください。"
        )
      end
    end

    context "同じIPv4から1時間に10回送ったあと" do
      before do
        10.times do |n|
          post user_password_path, params: { user: { email: "unknown#{n}@example.com" } },
            headers: forwarded_for("203.0.113.9")
        end
      end

      it "IPv6の形で書かれた同じIPv4からも送らない" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("::ffff:203.0.113.9")

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
      end
    end

    context "同じIPv6の/64から1時間に10回送ったあと" do
      before do
        10.times do |n|
          post user_password_path, params: { user: { email: "unknown#{n}@example.com" } },
            headers: forwarded_for("2001:db8:1:2::#{n + 1}")
        end
      end

      it "同じ/64の別のアドレスからは送らない" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("2001:db8:1:2:ffff::1")

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
      end

      it "別の/64からは送る" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("2001:db8:1:3::1")

        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "user@example.com" ])
      end
    end
  end

  # The address list as Rails receives it. Each proxy adds the address that connected to it:
  # CloudFront adds the visitor, kamal-proxy adds CloudFront, and Thruster adds kamal-proxy.
  def forwarded_for(visitor_ip)
    { "X-Forwarded-For" => "#{visitor_ip}, 10.0.1.5, 172.18.0.2" }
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
