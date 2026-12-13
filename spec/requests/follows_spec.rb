require "rails_helper"

RSpec.describe "/users/:user_id/follow", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:page) { Nokogiri::HTML5(response.body) }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  def expect_empty_follow_list(label, empty_message)
    expect(response).to have_http_status(:ok)
    list_page = Nokogiri::HTML5(response.body)
    expect(list_page.at_css("h1").text).to include(label)
    expect(list_page.text).to include(empty_message)
  end

  def expect_follow_list_profile_links(expected)
    expect(response).to have_http_status(:ok)
    list_page = Nokogiri::HTML5(response.body)
    links = list_page.css("main li a")
    expect(links.map { |link| link["href"] }).to eq(expected.map { |account| user_path(account) })

    user_path = links.first["href"]
    get user_path
    expect(Nokogiri::HTML5(response.body).at_css("h1").text).to eq("ユーザ ##{expected.first.id}")
  end

  it "未ログインの場合はフォローと解除ができない" do
    post user_follow_path(other_user)
    expect(response).to redirect_to(new_user_session_path)

    delete user_follow_path(other_user)
    expect(response).to redirect_to(new_user_session_path)
  end

  it "未ログインの場合はフォロー関係の一覧を閲覧できない" do
    get following_user_path(other_user)
    expect(response).to redirect_to(new_user_session_path)

    get followers_user_path(other_user)
    expect(response).to redirect_to(new_user_session_path)
  end

  context "ログイン済みの場合" do
    before { sign_in_as(user) }

    it "相手のプロフィールからフォローと解除ができ、ボタンと人数が更新される" do
      get user_path(other_user)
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

      updated_page = Nokogiri::HTML5(response.body)
      form = updated_page.at_css("form[action='#{user_follow_path(other_user)}']")
      expect(form.at_css("button").text).to eq("フォロー解除")
      expect(form["data-turbo-confirm"]).to be_nil
      expect(updated_page.text).to include("フォロワー 1人", "フォロー中 0人")
      expect(other_user.following).to be_empty

      user_follow_path = form["action"]
      post user_follow_path, params: { _method: form.at_css("input[name='_method']")["value"] }
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(user_path(other_user))
      follow_redirect!

      updated_page = Nokogiri::HTML5(response.body)
      expect(updated_page.at_css("form[action='#{user_follow_path(other_user)}'] button").text).to eq("フォロー")
      expect(updated_page.text).to include("フォロワー 0人")
    end

    it "自分のプロフィールに操作を表示せず、直接送信された自己フォローも拒否する" do
      get user_path(user)
      expect(page.at_css("form[action='#{user_follow_path(user)}']")).to be_nil

      expect { post user_follow_path(user) }.not_to change { user.reload.following.count }
      expect(response).to have_http_status(422)
    end

    it "フォローが再送されても成立日時を維持し、解除済みの解除も成功する" do
      followed_at = 2.days.ago.change(usec: 0)
      travel_to followed_at do
        post user_follow_path(other_user)
        expect(response).to have_http_status(:see_other)
      end
      relationship = Follow.find_by!(follower: user, followed: other_user)

      expect { post user_follow_path(other_user) }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)
      expect(relationship.reload.created_at).to eq(followed_at)

      delete user_follow_path(other_user)
      expect(response).to have_http_status(:see_other)
      expect { delete user_follow_path(other_user) }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)

      post user_follow_path(other_user)
      expect(response).to have_http_status(:see_other)
      expect(Follow.find_by!(follower: user, followed: other_user).created_at).to be > relationship.created_at
    end

    it "存在しないユーザーのフォロー・解除には404を返す" do
      user_follow_path = user_follow_path(User.maximum(:id) + 1)
      post user_follow_path
      expect(response).to have_http_status(:not_found)

      delete user_follow_path
      expect(response).to have_http_status(:not_found)
    end

    it "自分と他のユーザーのプロフィールの人数から、それぞれの空の一覧を開ける" do
      [ user, other_user ].each do |account|
        get user_path(account)
        profile = Nokogiri::HTML5(response.body)
        following_link = profile.at_css("a[href='#{following_user_path(account)}']")
        followers_link = profile.at_css("a[href='#{followers_user_path(account)}']")
        expect(following_link&.text).to eq("フォロー中 0人")
        expect(followers_link&.text).to eq("フォロワー 0人")

        following_user_path = following_link["href"]
        get following_user_path
        expect_empty_follow_list("フォロー中", "フォロー中のユーザはいません")

        followers_user_path = followers_link["href"]
        get followers_user_path
        expect_empty_follow_list("フォロワー", "フォロワーはいません")
      end
    end

    it "両方向の一覧を成立日時とIDの降順で表示し、プロフィールに移動できる" do
      same_time = 1.day.ago
      older_time = 2.days.ago
      first_account = User.create!(email: "first@example.com", password: "password123")
      second_account = User.create!(email: "second@example.com", password: "password123")
      older_account = User.create!(email: "older@example.com", password: "password123")

      Follow.create!(follower: other_user, followed: first_account, created_at: same_time)
      Follow.create!(follower: other_user, followed: second_account, created_at: same_time)
      Follow.create!(follower: other_user, followed: older_account, created_at: older_time)

      Follow.create!(follower: second_account, followed: other_user, created_at: same_time)
      Follow.create!(follower: first_account, followed: other_user, created_at: same_time)
      Follow.create!(follower: older_account, followed: other_user, created_at: older_time)

      get user_path(other_user)
      expect(page.at_css("a[href='#{following_user_path(other_user)}']").text).to eq("フォロー中 3人")
      expect(page.at_css("a[href='#{followers_user_path(other_user)}']").text).to eq("フォロワー 3人")

      get following_user_path(other_user)
      expect_follow_list_profile_links([ second_account, first_account, older_account ])

      get followers_user_path(other_user)
      expect_follow_list_profile_links([ first_account, second_account, older_account ])
    end

    it "退会すると両方向の関係が消え、残ったユーザーの人数と一覧に反映される" do
      third_user = User.create!(email: "third@example.com", password: "password123")
      Follow.create!(follower: user, followed: other_user)
      Follow.create!(follower: other_user, followed: user)
      Follow.create!(follower: third_user, followed: other_user)

      delete user_registration_path
      expect(response).to redirect_to(root_path)
      expect(User.exists?(user.id)).to be(false)

      sign_in_as(third_user)
      get user_path(other_user)
      following_link = page.at_css("a[href='#{following_user_path(other_user)}']")
      followers_link = page.at_css("a[href='#{followers_user_path(other_user)}']")
      expect(following_link.text).to eq("フォロー中 0人")
      expect(followers_link.text).to eq("フォロワー 1人")

      following_user_path = following_link["href"]
      get following_user_path
      expect(Nokogiri::HTML5(response.body).css("main li a")).to be_empty

      followers_user_path = followers_link["href"]
      get followers_user_path
      expect(Nokogiri::HTML5(response.body).css("main li a").map { |link| link["href"] }).to eq([ user_path(third_user) ])
    end
  end
end
