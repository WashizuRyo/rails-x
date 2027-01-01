require "rails_helper"

RSpec.describe "メールアドレスの確認", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  describe "POST /users" do
    it "新規登録画面でメールアドレスとパスワードを送信すると、そのアドレスに件名「メールアドレスの確認」のメールが1通届く" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }

      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([ "new-user@example.com" ])
      expect(mail.from).to eq([ "no-reply@rails-x.washizu.link" ])
      expect(mail.subject).to eq("メールアドレスの確認")
      expect(mail.html_part.decoded).to include("メールアドレスを確認する", '<html lang="ja">')
      expect(mail.text_part.decoded).to include("3日")
    end

    context "メールの送信回数の制限（1時間に、同じ宛先へ3回、同じ接続元から10回まで）" do
      it "同じ宛先への送信は、パスワード再設定・確認メールの再送・アドレス変更・新規登録の4つを合わせて1時間に3回までとし、ほかの3つを1回ずつ行ったあとの新規登録は4回目として拒否し、アカウントを作らない" do
        create_confirmed_user(email: "old@example.com")
        post user_password_path, params: { user: { email: "target@example.com" } }
        post user_confirmation_path, params: { user: { email: "target@example.com" } }
        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
        put user_registration_path, params: { user: { email: "target@example.com", current_password: "password123" } }
        delete destroy_user_session_path
        ActionMailer::Base.deliveries.clear

        expect {
          post user_registration_path, params: {
            user: { email: "target@example.com", password: "password123", password_confirmation: "password123" }
          }
        }.not_to change(User, :count)

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_registration_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=alert]").text).to eq(
          "送信の回数が上限に達しました。しばらくしてからお試しください。"
        )
      end

      it "同じ接続元からの送信は、パスワード再設定・確認メールの再送・アドレス変更・新規登録の4つを合わせて1時間に10回までとし、10回目のメールは届き、11回目の新規登録は初めての宛先でも拒否する" do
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
        expect(ActionMailer::Base.deliveries.last.to).to eq([ "change1@example.com" ])
        delete destroy_user_session_path
        ActionMailer::Base.deliveries.clear

        post user_registration_path, params: {
          user: { email: "another@example.com", password: "password123", password_confirmation: "password123" }
        }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_registration_path)
      end
    end
  end

  describe "POST /users/sign_in" do
    before do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
    end

    it "アカウントを新規登録した人が、確認メールのリンクを開かずにログインしようとすると、パスワードが正しくてもログイン画面に戻される" do
      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=alert]").text).to eq(
        "メールアドレスの確認が済んでいません。確認メールのリンクを開いてください。"
      )
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "アカウントを新規登録した人が確認メールのリンクを開くと、自動ではログインせずにログイン画面に移り、登録したパスワードでログインできる" do
      user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
      get user_confirmation_path

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.parsed_body.at_css("[role=status]").text).to eq(
        "メールアドレスが確認できました。"
      )
      get edit_user_registration_path
      expect(response).to redirect_to(new_user_session_path)

      post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }
      get edit_user_registration_path
      expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
    end

    it "確認メールのリンクを開いてアカウントの確認を済ませた人が、同じリンクをもう一度開くと、確認済みなのでログインするよう案内が出る" do
      user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
      2.times { get user_confirmation_path }

      expect(response.parsed_body.css("[role=alert] li").map(&:text)).to eq([ "メールアドレスは確認済みです。ログインしてください。" ])
    end

    context "確認メールのリンクの期限（3日）の直前と直後" do
      it "アカウントの新規登録から3日たつ1分前に確認メールのリンクを開くと、ログインできるようになる" do
        travel 3.days - 1.minute do
          user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
          get user_confirmation_path
          post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

          get edit_user_registration_path
          expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
        end
      end

      it "アカウントの新規登録から3日と1分後に確認メールのリンクを開くと、期限切れのエラーとアドレス入力済みの再送画面が出て、ログインはできないまま" do
        travel 3.days + 1.minute do
          user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
          get user_confirmation_path

          page = response.parsed_body
          expect(page.at_css("[role=alert] h2").text.strip).to eq("1件のエラーがあります。")
          expect(page.css("[role=alert] li").map(&:text)).to eq([ "メールアドレスの確認期限（3日）が切れました。確認メールを再送してください。" ])
          expect(page.at_css("h1").text).to eq("確認メールの再送")
          expect(page.at_css("form[action='/users/confirmation'] input[name='user[email]']")["value"]).to eq("new-user@example.com")

          post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }
          get edit_user_registration_path
          expect(response).to redirect_to(new_user_session_path)
        end
      end
    end
  end

  describe "GET /users/confirmation" do
    it "確認メールのリンクが途中で切れていて、確認用の文字列が違うか空のまま開くと、再送画面にリンクが無効だというエラーが出る" do
      [ "broken", "" ].each do |confirmation_token|
        get user_confirmation_path(confirmation_token:)

        page = response.parsed_body
        expect(page.at_css("h1").text).to eq("確認メールの再送")
        expect(page.css("[role=alert] li").map(&:text)).to eq([ "確認メールのリンクは無効です" ]), confirmation_token.inspect
      end
    end
  end

  describe "POST /users/confirmation" do
    it "確認メールのリンクが期限切れになった人が、ログイン画面の「確認メールが届かない場合」から再送し、新しく届いたリンクを開くとログインできる" do
      post user_registration_path, params: {
        user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
      }
      ActionMailer::Base.deliveries.clear

      travel 3.days + 1.minute do
        get new_user_session_path
        new_user_confirmation_path = response.parsed_body.at_xpath("//a[text()='確認メールが届かない場合']")["href"]
        get new_user_confirmation_path
        expect(response.parsed_body.at_css("h1").text).to eq("確認メールの再送")

        user_confirmation_path = response.parsed_body.at_css("main form")["action"]
        post user_confirmation_path, params: { user: { email: "new-user@example.com" } }
        user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
        get user_confirmation_path
        post user_session_path, params: { user: { email: "new-user@example.com", password: "password123" } }

        get edit_user_registration_path
        expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new-user@example.com")
      end
    end

    it "再送画面に、アカウントのないアドレス・確認済みのアドレス・未確認のアドレスのどれを入力しても、ログイン画面に同じ案内が出て、アカウントの有無がわからない" do
      create_confirmed_user(email: "confirmed@example.com")
      post user_registration_path, params: {
        user: { email: "unconfirmed@example.com", password: "password123", password_confirmation: "password123" }
      }

      %w[unknown@example.com confirmed@example.com unconfirmed@example.com].each do |email|
        post user_confirmation_path, params: { user: { email: } }

        expect(response).to redirect_to(new_user_session_path), email
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "メールアドレスが登録済みで、確認が済んでいない場合、確認メールが数分以内に送信されます。"
        ), email
      end
    end

    context "メールの送信回数の制限（1時間に、同じ宛先へ3回、同じ接続元から10回まで）" do
      it "新規登録で1通、再送画面から2通の確認メールを同じアドレスに送ったあと、もう一度再送しようとすると、メールは届かず、再送画面に上限の案内が出る" do
        post user_registration_path, params: {
          user: { email: "new-user@example.com", password: "password123", password_confirmation: "password123" }
        }
        2.times { post user_confirmation_path, params: { user: { email: "new-user@example.com" } } }
        expect(ActionMailer::Base.deliveries.map(&:to)).to eq([ [ "new-user@example.com" ] ] * 3)
        ActionMailer::Base.deliveries.clear

        post user_confirmation_path, params: { user: { email: "new-user@example.com" } }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_confirmation_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=alert]").text).to eq(
          "送信の回数が上限に達しました。しばらくしてからお試しください。"
        )
      end

      it "アドレス変更の確認待ちの人に確認メールを3通送ったあと、再送画面に元のアドレスを入力すると、新しいアドレスに4通目は届かず、変更待ちだとわからないよう通常と同じ案内が出る" do
        create_confirmed_user(email: "old@example.com")
        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
        put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
        delete destroy_user_session_path
        2.times { post user_confirmation_path, params: { user: { email: "new@example.com" } } }
        expect(ActionMailer::Base.deliveries.map(&:to)).to eq([ [ "new@example.com" ] ] * 3)
        ActionMailer::Base.deliveries.clear

        post user_confirmation_path, params: { user: { email: "old@example.com" } }

        expect(ActionMailer::Base.deliveries).to be_empty
        expect(response).to redirect_to(new_user_session_path)
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "メールアドレスが登録済みで、確認が済んでいない場合、確認メールが数分以内に送信されます。"
        )
      end
    end
  end

  describe "PUT /users" do
    context "ログイン中の利用者が、アカウント設定で新しいアドレスへの変更を申し込んだあと" do
      before do
        create_confirmed_user(email: "old@example.com")
        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
        put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
      end

      it "アカウント設定でアドレスを変更しても、新しいアドレスに届いた確認メールのリンクを開くまでは、新しいアドレスではログインできず、元のアドレスでログインできる" do
        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
        follow_redirect!
        expect(response.parsed_body.at_css("[role=status]").text).to eq(
          "アカウント情報を変更しました。新しいメールアドレスは、確認メールのリンクを開くと有効になります。"
        )
        delete destroy_user_session_path

        post user_session_path, params: { user: { email: "new@example.com", password: "password123" } }
        get edit_user_registration_path
        expect(response).to redirect_to(new_user_session_path)

        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
        get edit_user_registration_path
        expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("old@example.com")
      end

      it "アカウント設定でアドレスを変更し、新しいアドレスに届いた確認メールのリンクを開くと、元のアドレスではログインできなくなり、新しいアドレスでログインできる" do
        delete destroy_user_session_path

        user_confirmation_path = ActionMailer::Base.deliveries.sole.text_part.decoded[%r{https?://\S+}]
        get user_confirmation_path

        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
        get edit_user_registration_path
        expect(response).to redirect_to(new_user_session_path)

        post user_session_path, params: { user: { email: "new@example.com", password: "password123" } }
        get edit_user_registration_path
        expect(response.parsed_body.at_css("input[name='user[email]']")["value"]).to eq("new@example.com")
      end
    end

    context "メールの送信回数の制限（1時間に、同じ宛先へ3回、同じ接続元から10回まで）" do
      it "アカウント設定で同じ新しいアドレスへの変更を3回申し込んだあと、4回目に新しいパスワードも一緒に送ると、メールは届かず、パスワードも元のまま変わらない" do
        create_confirmed_user(email: "old@example.com")
        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }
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

      it "アドレスを変えずにアカウント設定を22回保存しても、毎回保存でき、そのあとアドレスを変更すると確認メールが届く" do
        create_confirmed_user(email: "old@example.com")
        post user_session_path, params: { user: { email: "old@example.com", password: "password123" } }

        11.times do
          # The same address, apart from case and spaces.
          put user_registration_path, params: { user: { email: " Old@Example.com ", current_password: "password123" } }
          expect(response).to redirect_to(root_path)
          # No address at all.
          put user_registration_path, params: { user: { password: "", current_password: "password123" } }
          expect(response).to redirect_to(root_path)
        end

        put user_registration_path, params: { user: { email: "new@example.com", current_password: "password123" } }
        expect(ActionMailer::Base.deliveries.sole.to).to eq([ "new@example.com" ])
      end
    end
  end
end
