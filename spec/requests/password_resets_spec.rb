require "rails_helper"

RSpec.describe "パスワードの再設定", type: :request do
  let!(:user) { create_confirmed_user(email: "user@example.com") }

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
        "メールアドレスが登録済みの場合、パスワード再設定用のメールが数分以内に送信されます。"
      )
    end

    it "未登録のメールアドレスでも、ログイン画面に移って同じ案内を出す" do
      post user_password_path, params: { user: { email: "unknown@example.com" } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "メールアドレスが登録済みの場合、パスワード再設定用のメールが数分以内に送信されます。"
      )
    end

    it "メールアドレスがない、または形が正しくないリクエストでもエラーにしない" do
      [ {}, { user: "text" }, { user: { email: [ user.email ] } }, { user: { email: { a: "b" } } } ].each do |params|
        post user_password_path, params: params

        expect(response).to redirect_to(new_user_session_path), "params: #{params}"
      end
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "CloudFrontが知らせたアドレスからポート番号を除いて、利用者のアドレスにする" do
      {
        "203.0.113.9:50000" => "203.0.113.9",
        "2001:db8:1:2::1:50000" => "2001:db8:1:2::1",
        "2001:0db8:0001:0002:0000:0000:0000:0001:50000" => "2001:db8:1:2::1"
      }.each do |header, address|
        post user_password_path, params: { user: { email: "unknown@example.com" } },
          headers: forwarded_for("198.51.100.1").merge("CloudFront-Viewer-Address" => header)

        expect(request.remote_ip).to eq(address), "#{header} -> #{request.remote_ip}"
      end
    end

    it "CloudFrontが知らせたアドレスがない、または正しくないときは、経由したサーバーの一覧からアドレスを決める" do
      [ nil, "", "unknown", ":50000", "203.0.113.9", "203.0.113.999:50000", "203.0.113.9/8:50000", "fe80::1%eth0:50000" ].each do |header|
        post user_password_path, params: { user: { email: "" } },
          headers: forwarded_for("203.0.113.9").merge("CloudFront-Viewer-Address" => header).compact

        expect(response).to redirect_to(new_user_session_path), "#{header.inspect} -> #{response.status}"
        expect(request.remote_ip).to eq("192.0.2.10"), "#{header.inspect} -> #{request.remote_ip}"
      end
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
        other_user = create_confirmed_user(email: "other@example.com")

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

    it "未登録の宛先でも、1時間に3回送ったあとの4回目は、登録済みの宛先と同じ案内を出す" do
      3.times { post user_password_path, params: { user: { email: "unknown@example.com" } } }

      post user_password_path, params: { user: { email: "unknown@example.com" } }

      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    it "メールアドレスが空の送信は、1時間に3回したあとの4回目も、宛先の制限にかけずに通常の案内を出す" do
      3.times { post user_password_path, params: { user: { email: "" } } }

      post user_password_path, params: { user: { email: " " } }

      expect(response).to redirect_to(new_user_session_path)
    end

    it "同じ接続元から1時間に10回、別々の宛先に送ったあとの11回目は、宛先を変えても送らず、入力画面に戻って案内を出す" do
      10.times { |n| post user_password_path, params: { user: { email: "unknown#{n}@example.com" } } }

      post user_password_path, params: { user: { email: user.email } }

      expect(ActionMailer::Base.deliveries).to be_empty
      expect(response).to redirect_to(new_user_password_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "送信の回数が上限に達しました。しばらくしてからお試しください。"
      )
    end

    context "同じIPv4から1時間に10回送ったあと" do
      before do
        10.times do |n|
          post user_password_path, params: { user: { email: "unknown#{n}@example.com" } },
            headers: forwarded_for("203.0.113.9")
        end
      end

      it "同じCloudFrontのアドレスを通る、別の利用者からは送る" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("203.0.113.10")

        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "user@example.com" ])
      end

      it "ポート番号が変わっても、同じ利用者として数える" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("203.0.113.9", port: 50001)

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
      end

      it "X-Forwarded-Forを偽っても、同じ利用者として数える" do
        post user_password_path, params: { user: { email: user.email } },
          headers: forwarded_for("203.0.113.9").merge("X-Forwarded-For" => "1.2.3.4, 203.0.113.9, 192.0.2.11, 172.18.0.2")

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_password_path)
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

    it "再設定メールのリンクでパスワードを変えた人が、同じリンクか、確認用の文字列が空のリンクからもう一度変えようとすると、リンクが無効だというエラーが出る" do
      post user_password_path, params: { user: { email: "user@example.com" } }
      url = URI.parse(ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}])
      token = Rack::Utils.parse_query(url.query).fetch("reset_password_token")
      put user_password_path, params: {
        user: { reset_password_token: token, password: "new-password123", password_confirmation: "new-password123" }
      }
      delete destroy_user_session_path

      [ token, "" ].each do |reset_password_token|
        put user_password_path, params: {
          user: { reset_password_token:, password: "other-password123", password_confirmation: "other-password123" }
        }

        expect(response.parsed_body.css("[role=alert] li").map(&:text)).to eq([ "パスワード再設定用リンクは無効です" ]), reset_password_token.inspect
      end
    end

    it "再設定メールのリンクの期限（6時間）が切れたあとに新しいパスワードを送信すると、期限切れのエラーが出て、パスワードは変わらない" do
      post user_password_path, params: { user: { email: "user@example.com" } }
      url = URI.parse(ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}])
      token = Rack::Utils.parse_query(url.query).fetch("reset_password_token")

      travel 6.hours + 1.minute do
        put user_password_path, params: {
          user: { reset_password_token: token, password: "new-password123", password_confirmation: "new-password123" }
        }

        expect(response.parsed_body.css("[role=alert] li").map(&:text)).to eq(
          [ "パスワード再設定用リンクの有効期限が切れました。ログイン画面の「パスワードを忘れた場合」から、もう一度申し込んでください。" ]
        )
        post user_session_path, params: { user: { email: "user@example.com", password: "password123" } }
        expect(response).to redirect_to(root_path)
      end
    end
  end
end
