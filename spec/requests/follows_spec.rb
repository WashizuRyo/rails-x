require "rails_helper"

RSpec.describe "/users/:user_id/follow", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:other_user_profile_path) { "/users/#{other_user.id}" }
  let(:other_user_follow_path) { "#{other_user_profile_path}/follow" }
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

  it "未ログインの場合はフォローと解除ができない" do
    post other_user_follow_path
    expect(response).to redirect_to(new_user_session_path)

    delete other_user_follow_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "未ログインの場合はフォロー関係の一覧を閲覧できない" do
    %w[following followers].each do |list|
      get "#{other_user_profile_path}/#{list}"
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  context "ログイン済みの場合" do
    before { sign_in_as(user) }

    it "相手のプロフィールからフォローと解除ができ、ボタンと人数が更新される" do
      get other_user_profile_path
      form = page.at_css("form[action='#{other_user_follow_path}']")
      expect(form).to be_present
      expect(form.at_css("button").text).to eq("フォロー")
      expect(form["data-turbo-confirm"]).to be_nil
      expect(page.text).to include("フォロワー 0人")

      user_follow_path = form["action"]
      post user_follow_path
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(other_user_profile_path)
      follow_redirect!

      updated_page = Nokogiri::HTML5(response.body)
      form = updated_page.at_css("form[action='#{other_user_follow_path}']")
      expect(form.at_css("button").text).to eq("フォロー解除")
      expect(form["data-turbo-confirm"]).to be_nil
      expect(updated_page.text).to include("フォロワー 1人", "フォロー中 0人")
      expect(other_user.following).to be_empty

      user_follow_path = form["action"]
      post user_follow_path, params: { _method: form.at_css("input[name='_method']")["value"] }
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(other_user_profile_path)
      follow_redirect!

      updated_page = Nokogiri::HTML5(response.body)
      expect(updated_page.at_css("form[action='#{other_user_follow_path}'] button").text).to eq("フォロー")
      expect(updated_page.text).to include("フォロワー 0人")
    end

    it "自分のプロフィールに操作を表示せず、直接送信された自己フォローも拒否する" do
      self_other_user_follow_path = "/users/#{user.id}/follow"
      get "/users/#{user.id}"
      expect(page.at_css("form[action='#{self_other_user_follow_path}']")).to be_nil

      expect { post self_other_user_follow_path }.not_to change { user.reload.following.count }
      expect(response).to have_http_status(422)
    end

    it "フォローが再送されても成立日時を維持し、解除済みの解除も成功する" do
      followed_at = 2.days.ago.change(usec: 0)
      travel_to followed_at do
        post other_user_follow_path
        expect(response).to have_http_status(:see_other)
      end
      relationship = Follow.find_by!(follower: user, followed: other_user)

      expect { post other_user_follow_path }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)
      expect(relationship.reload.created_at).to eq(followed_at)

      delete other_user_follow_path
      expect(response).to have_http_status(:see_other)
      expect { delete other_user_follow_path }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)

      post other_user_follow_path
      expect(response).to have_http_status(:see_other)
      expect(Follow.find_by!(follower: user, followed: other_user).created_at).to be > relationship.created_at
    end

    it "存在しないユーザーのフォロー・解除には404を返す" do
      missing_path = "/users/#{User.maximum(:id) + 1}/follow"
      post missing_path
      expect(response).to have_http_status(:not_found)

      delete missing_path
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

      get other_user_profile_path
      expect(page.at_css("a[href='#{other_user_profile_path}/following']").text).to eq("フォロー中 3人")
      expect(page.at_css("a[href='#{other_user_profile_path}/followers']").text).to eq("フォロワー 3人")

      {
        "following" => [ second_account, first_account, older_account ],
        "followers" => [ first_account, second_account, older_account ]
      }.each do |list, expected|
        get "#{other_user_profile_path}/#{list}"
        expect(response).to have_http_status(:ok)
        list_page = Nokogiri::HTML5(response.body)
        links = list_page.css("main li a")
        expect(links.map { |link| link["href"] }).to eq(expected.map { |account| user_path(account) })

        user_path = links.first["href"]
        get user_path
        expect(Nokogiri::HTML5(response.body).at_css("h1").text).to eq("ユーザ ##{expected.first.id}")
      end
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
      get other_user_profile_path
      following_link = page.at_css("a[href='#{other_user_profile_path}/following']")
      followers_link = page.at_css("a[href='#{other_user_profile_path}/followers']")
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
