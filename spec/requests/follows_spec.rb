require "rails_helper"

RSpec.describe "ユーザのフォロー", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  describe "POST /users/:user_id/follow" do
    it "未ログインの場合はフォローできない" do
      post user_follow_path(other_user)
      expect(response).to redirect_to(new_user_session_path)
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "ユーザをフォローすると、ボタンとフォロワー数が更新される" do
        get user_path(other_user)
        page = Nokogiri::HTML5(response.body)
        form = page.at_css("form[action='#{user_follow_path(other_user)}']")
        expect(form).to be_present
        expect(form.at_css("button").text).to eq("フォロー")
        expect(form["data-turbo-confirm"]).to be_nil
        expect(page.text).to include("フォロワー 0人")

        user_follow_path = form["action"]
        post user_follow_path
        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(user_path(other_user))
        follow_redirect!

        page = Nokogiri::HTML5(response.body)
        form = page.at_css("form[action='#{user_follow_path(other_user)}']")
        expect(form.at_css("button").text).to eq("フォロー解除")
        expect(form["data-turbo-confirm"]).to be_nil
        expect(page.text).to include("フォロワー 1人", "フォロー中 0人")
        expect(other_user.following).to be_empty
      end

      it "自己フォローには422を返す" do
        post user_follow_path(user)
        expect(response).to have_http_status(422)
      end

      it "フォローを再送しても、フォロー中の人数と一覧の順番は変わらない" do
        another_user = User.create!(email: "another@example.com", password: "password123")
        Follow.create!(follower: user, followed: other_user, created_at: 2.days.ago)
        Follow.create!(follower: user, followed: another_user, created_at: 1.day.ago)

        post user_follow_path(other_user)
        expect(response).to have_http_status(:see_other)

        get user_path(user)
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("a[href='#{following_user_path(user)}']").text).to eq("フォロー中 2人")

        get following_user_path(user)
        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        expect(page.css("main li a").map { |link| link["href"] }).to eq([ user_path(another_user), user_path(other_user) ])
      end

      it "存在しないユーザーのフォローには404を返す" do
        post user_follow_path(User.maximum(:id) + 1)
        expect(response).to have_http_status(:not_found)
      end

      it "フォロー解除後に再フォローすると、相手がフォロー中の一覧の先頭に移る" do
        another_user = User.create!(email: "another@example.com", password: "password123")
        Follow.create!(follower: user, followed: other_user, created_at: 2.days.ago)
        Follow.create!(follower: user, followed: another_user, created_at: 1.day.ago)

        get following_user_path(user)
        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        expect(page.css("main li a").map { |link| link["href"] }).to eq([ user_path(another_user), user_path(other_user) ])

        delete user_follow_path(other_user)
        expect(response).to have_http_status(:see_other)

        post user_follow_path(other_user)
        expect(response).to have_http_status(:see_other)

        get following_user_path(user)
        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        expect(page.css("main li a").map { |link| link["href"] }).to eq([ user_path(other_user), user_path(another_user) ])
      end
    end
  end

  describe "GET /users/:id/following" do
    it "未ログインの場合はフォロー中の一覧を閲覧できない" do
      get following_user_path(other_user)
      expect(response).to redirect_to(new_user_session_path)
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "フォロー中のユーザーがいないときは、空の案内を表示する" do
        [ user, other_user ].each do |account|
          get following_user_path(account)
          expect(response).to have_http_status(:ok)
          page = Nokogiri::HTML5(response.body)
          expect(page.text).to include("フォロー中のユーザはいません")
        end
      end

      it "フォロー中のユーザーへのプロフィールリンクを成立日時とIDの降順で表示する" do
        same_time = 1.day.ago
        older_time = 2.days.ago
        first_account = User.create!(email: "first@example.com", password: "password123")
        second_account = User.create!(email: "second@example.com", password: "password123")
        older_account = User.create!(email: "older@example.com", password: "password123")

        Follow.create!(follower: other_user, followed: first_account, created_at: same_time)
        Follow.create!(follower: other_user, followed: second_account, created_at: same_time)
        Follow.create!(follower: other_user, followed: older_account, created_at: older_time)

        get following_user_path(other_user)
        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        links = page.css("main li a")
        expect(links.map { |link| link["href"] }).to eq([ user_path(second_account), user_path(first_account), user_path(older_account) ])
      end
    end
  end

  describe "GET /users/:id/followers" do
    it "未ログインの場合はフォロワーの一覧を閲覧できない" do
      get followers_user_path(other_user)
      expect(response).to redirect_to(new_user_session_path)
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "フォロワーがいないときは、空の案内を表示する" do
        [ user, other_user ].each do |account|
          get followers_user_path(account)
          expect(response).to have_http_status(:ok)
          page = Nokogiri::HTML5(response.body)
          expect(page.text).to include("フォロワーはいません")
        end
      end

      it "フォロワーへのプロフィールリンクを成立日時とIDの降順で表示する" do
        same_time = 1.day.ago
        older_time = 2.days.ago
        first_account = User.create!(email: "first@example.com", password: "password123")
        second_account = User.create!(email: "second@example.com", password: "password123")
        older_account = User.create!(email: "older@example.com", password: "password123")

        Follow.create!(follower: second_account, followed: other_user, created_at: same_time)
        Follow.create!(follower: first_account, followed: other_user, created_at: same_time)
        Follow.create!(follower: older_account, followed: other_user, created_at: older_time)

        get followers_user_path(other_user)
        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        links = page.css("main li a")
        expect(links.map { |link| link["href"] }).to eq([ user_path(first_account), user_path(second_account), user_path(older_account) ])
      end
    end
  end

  describe "DELETE /users/:user_id/follow" do
    it "未ログインの場合はフォローを解除できない" do
      delete user_follow_path(other_user)
      expect(response).to redirect_to(new_user_session_path)
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "相手のプロフィールからフォローを解除すると、ボタンとフォロワー数が更新される" do
        Follow.create!(follower: user, followed: other_user)

        get user_path(other_user)
        page = Nokogiri::HTML5(response.body)
        form = page.at_css("form[action='#{user_follow_path(other_user)}']")
        user_follow_path = form["action"]
        post user_follow_path, params: { _method: form.at_css("input[name='_method']")["value"] }
        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(user_path(other_user))
        follow_redirect!

        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("form[action='#{user_follow_path(other_user)}'] button").text).to eq("フォロー")
        expect(page.text).to include("フォロワー 0人")
      end

      it "解除を再送しても成功し、件数は変わらない" do
        Follow.create!(follower: user, followed: other_user)
        delete user_follow_path(other_user)
        expect(response).to have_http_status(:see_other)

        expect { delete user_follow_path(other_user) }.not_to change(Follow, :count)
        expect(response).to have_http_status(:see_other)
      end

      it "存在しないユーザーのフォロー解除には404を返す" do
        delete user_follow_path(User.maximum(:id) + 1)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET /users/:id" do
    before { sign_in_as(user) }

    it "自分のプロフィールにフォロー操作を表示しない" do
      get user_path(user)
      page = Nokogiri::HTML5(response.body)
      expect(page.at_css("form[action='#{user_follow_path(user)}']")).to be_nil
    end

    it "自分と他のユーザのプロフィールに、フォロー中とフォロワーの一覧へのリンクが表示される" do
      [ user, other_user ].each do |account|
        get user_path(account)
        page = Nokogiri::HTML5(response.body)
        following_link = page.at_css("a[href='#{following_user_path(account)}']")
        followers_link = page.at_css("a[href='#{followers_user_path(account)}']")
        expect(following_link&.text).to eq("フォロー中 0人")
        expect(followers_link&.text).to eq("フォロワー 0人")
      end
    end
  end

  describe "DELETE /users" do
    before { sign_in_as(user) }

    it "フォローしていたユーザーが退会すると、フォローから消える" do
      Follow.create!(follower: user, followed: other_user)
      Follow.create!(follower: other_user, followed: user)

      delete user_registration_path
      expect(response).to redirect_to(root_path)

      sign_in_as(other_user)
      get user_path(other_user)
      page = Nokogiri::HTML5(response.body)
      expect(page.at_css("a[href='#{following_user_path(other_user)}']").text).to eq("フォロー中 0人")
    end

    it "自分をフォローしていたユーザーが退会すると、フォロワーから消える" do
      third_user = User.create!(email: "third@example.com", password: "password123")
      Follow.create!(follower: user, followed: other_user)
      Follow.create!(follower: other_user, followed: user)
      Follow.create!(follower: third_user, followed: other_user)

      delete user_registration_path
      expect(response).to redirect_to(root_path)

      sign_in_as(other_user)
      get user_path(other_user)
      page = Nokogiri::HTML5(response.body)
      expect(page.at_css("a[href='#{followers_user_path(other_user)}']").text).to eq("フォロワー 1人")
    end
  end
end
