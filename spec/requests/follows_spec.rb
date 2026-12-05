require "rails_helper"

RSpec.describe "フォロー", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:profile_path) { "/users/#{other_user.id}" }
  let(:follow_path) { "#{profile_path}/follow" }
  let(:page) { Nokogiri::HTML5(response.body) }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  it "未ログインの場合はフォローと解除ができない" do
    post follow_path
    expect(response).to redirect_to(new_user_session_path)

    delete follow_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "未ログインの場合はフォロー関係の一覧を閲覧できない" do
    %w[following followers].each do |list|
      get "#{profile_path}/#{list}"
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  context "ログイン済みの場合" do
    before { sign_in_as(user) }

    it "相手のプロフィールからフォローと解除ができ、ボタンと人数が更新される" do
      get profile_path
      form = page.at_css("form[action='#{follow_path}']")
      expect(form).to be_present
      expect(form.at_css("button").text).to eq("フォロー")
      expect(form["data-turbo-confirm"]).to be_nil
      expect(page.text).to include("フォロワー 0人")

      post form["action"]
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(profile_path)
      follow_redirect!

      updated_page = Nokogiri::HTML5(response.body)
      form = updated_page.at_css("form[action='#{follow_path}']")
      expect(form.at_css("button").text).to eq("フォロー解除")
      expect(form["data-turbo-confirm"]).to be_nil
      expect(updated_page.text).to include("フォロワー 1人", "フォロー中 0人")
      expect(other_user.following).to be_empty

      post form["action"], params: { _method: form.at_css("input[name='_method']")["value"] }
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(profile_path)
      follow_redirect!

      updated_page = Nokogiri::HTML5(response.body)
      expect(updated_page.at_css("form[action='#{follow_path}'] button").text).to eq("フォロー")
      expect(updated_page.text).to include("フォロワー 0人")
    end

    it "自分のプロフィールに操作を表示せず、直接送信された自己フォローも拒否する" do
      self_follow_path = "/users/#{user.id}/follow"
      get "/users/#{user.id}"
      expect(page.at_css("form[action='#{self_follow_path}']")).to be_nil

      expect { post self_follow_path }.not_to change { user.reload.following.count }
      expect(response).to have_http_status(422)
    end

    it "フォローが再送されても成立日時を維持し、解除済みの解除も成功する" do
      followed_at = 2.days.ago.change(usec: 0)
      travel_to followed_at do
        post follow_path
        expect(response).to have_http_status(:see_other)
      end
      relationship = Follow.find_by!(follower: user, followed: other_user)

      expect { post follow_path }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)
      expect(relationship.reload.created_at).to eq(followed_at)

      delete follow_path
      expect(response).to have_http_status(:see_other)
      expect { delete follow_path }.not_to change(Follow, :count)
      expect(response).to have_http_status(:see_other)

      post follow_path
      expect(response).to have_http_status(:see_other)
      expect(Follow.find_by!(follower: user, followed: other_user).created_at).to be > relationship.created_at
    end

    it "他のユーザーのIDを送信しても、ログイン中のユーザーの関係だけを変更する" do
      third_user = User.create!(email: "third@example.com", password: "password123")
      Follow.create!(follower: third_user, followed: other_user)

      post follow_path, params: { follower_id: third_user.id }
      expect(other_user.followers).to contain_exactly(user, third_user)

      delete follow_path, params: { follower_id: third_user.id }
      expect(other_user.followers.reload).to contain_exactly(third_user)
    end

    it "重複登録の直後に解除されても、フォロー要求はプロフィールへ戻る" do
      relationship = Follow.create!(follower: user, followed: other_user)
      unique_conflict = false
      finish_unfollow = lambda do |*args|
        payload = args.last
        unique_conflict = true if payload[:exception]&.first == "ActiveRecord::RecordNotUnique"
        # Remove the row after the database rolls back the duplicate insert and before Rails looks it up.
        if unique_conflict && payload[:sql].start_with?("ROLLBACK TO SAVEPOINT")
          relationship.delete
        end
      end

      ActiveSupport::Notifications.subscribed(finish_unfollow, "sql.active_record") do
        post follow_path
      end

      expect(relationship).to be_destroyed
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(profile_path)
      follow_redirect!
      expect(page.text).to include("フォロワー 0人")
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
        {
          "following" => [ "フォロー中", "フォロー中のユーザはいません" ],
          "followers" => [ "フォロワー", "フォロワーはいません" ]
        }.each do |list, (label, empty_message)|
          path = "#{user_path(account)}/#{list}"
          get user_path(account)
          link = Nokogiri::HTML5(response.body).at_css("a[href='#{path}']")
          expect(link).to be_present
          expect(link.text).to eq("#{label} 0人")

          get link["href"]
          expect(response).to have_http_status(:ok)
          list_page = Nokogiri::HTML5(response.body)
          expect(list_page.at_css("h1").text).to include(label)
          expect(list_page.text).to include(empty_message)
        end
      end
    end

    it "両方向の一覧を成立日時とIDの降順で全件表示し、プロフィールに移動できる" do
      same_time = 1.day.ago
      accounts = Array.new(36) do |index|
        account = User.create!(email: "account#{index}@example.com", password: "password123")
        Follow.create!(follower: other_user, followed: account, created_at: same_time)
        Follow.create!(follower: account, followed: other_user, created_at: same_time)
        account
      end
      Follow.create!(follower: other_user, followed: user, created_at: 2.days.ago)

      get profile_path
      expect(page.at_css("a[href='#{profile_path}/following']").text).to eq("フォロー中 37人")
      expect(page.at_css("a[href='#{profile_path}/followers']").text).to eq("フォロワー 36人")

      { "following" => accounts.reverse + [ user ], "followers" => accounts.reverse }.each do |list, expected|
        get "#{profile_path}/#{list}"
        expect(response).to have_http_status(:ok)
        list_page = Nokogiri::HTML5(response.body)
        links = list_page.css("main li a")
        expect(links.map { |link| link["href"] }).to eq(expected.map { |account| user_path(account) })
        expect(list_page.text).not_to include(*expected.map(&:email), other_user.email)
        expect(list_page.css("main form")).to be_empty

        get links.first["href"]
        expect(Nokogiri::HTML5(response.body).at_css("h1").text).to eq("ユーザ ##{accounts.last.id}")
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
      get profile_path
      following_link = page.at_css("a[href='#{profile_path}/following']")
      followers_link = page.at_css("a[href='#{profile_path}/followers']")
      expect(following_link.text).to eq("フォロー中 0人")
      expect(followers_link.text).to eq("フォロワー 1人")

      get following_link["href"]
      expect(Nokogiri::HTML5(response.body).css("main li a")).to be_empty

      get followers_link["href"]
      expect(Nokogiri::HTML5(response.body).css("main li a").map { |link| link["href"] }).to eq([ user_path(third_user) ])
    end
  end
end
