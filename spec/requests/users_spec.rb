require "rails_helper"

RSpec.describe "ユーザ", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create_confirmed_user(email: "author@example.com") }
  let(:other_user) { create_confirmed_user(email: "other@example.com") }

  describe "GET /users/:id" do
    it "未ログインの場合はログイン画面へ移動する" do
      get user_path(user)

      expect(response).to redirect_to(new_user_session_path)
    end

    context "ログイン済みの場合" do
      before { sign_in user }

      it "閲覧対象のユーザーのポストだけを日時とIDの降順で表示する" do
        same_time = 1.day.ago
        other_user.posts.create!(body: "同時刻の古いポスト", created_at: same_time)
        other_user.posts.create!(body: "編集前の本文", created_at: same_time).update!(body: "編集後の本文")
        other_user.posts.create!(body: "最新のポスト")
        other_user.posts.create!(body: "以前のポスト", created_at: 2.days.ago)
        user.posts.create!(body: "自分のポスト")

        get user_path(other_user)

        page = Nokogiri::HTML5(response.body)
        expect(response).to have_http_status(:ok)
        expect(page.at_css("h1").text).to eq("ユーザ ##{other_user.id}")
        expect(page.text).not_to include(user.email, other_user.email)
        expect(page.css(".post-body").map(&:text)).to eq([
          "最新のポスト", "編集後の本文", "同時刻の古いポスト", "以前のポスト"
        ])
        author_links = page.css("article a[href='#{user_path(other_user)}']")
        expect(author_links.map(&:text)).to eq([ "ユーザ ##{other_user.id}" ] * 4)
        edited_posts = page.css("article").select { |article| article.text.include?("編集済み") }
        expect(edited_posts.map { |article| article.at_css(".post-body").text }).to eq([ "編集後の本文" ])
        expect(page.css("article a").map(&:text)).not_to include("編集")
        expect(page.css("article .post-actions form")).to be_empty
      end

      it "閲覧対象のユーザーの投稿とリポストを日時の降順で表示し、他のユーザーのリポストは表示しない" do
        user_post = user.posts.create!(body: "リポストされたポスト", created_at: 5.hours.ago)
        other_user_post = other_user.posts.create!(body: "本人のポスト", created_at: 4.hours.ago)
        Repost.create!(post: user_post, user: other_user, created_at: 3.hours.ago)
        Repost.create!(post: other_user_post, user: other_user, created_at: 2.hours.ago)
        Repost.create!(post: other_user_post, user: user, created_at: 1.hour.ago)

        get user_path(other_user)

        articles = Nokogiri::HTML5(response.body).css("article")
        rows = articles.map { |article| [ article.at_css(".post-body").text, article.at_css(".repost-label")&.text&.strip ] }
        expect(rows).to eq([
          [ "本人のポスト", "ユーザ ##{other_user.id} がリポスト" ],
          [ "リポストされたポスト", "ユーザ ##{other_user.id} がリポスト" ],
          [ "本人のポスト", nil ]
        ])
      end

      it "adds the year to last year's posts on a profile as soon as the new year starts in Japan" do
        other_user.posts.create!(body: "大晦日の前日のポスト", created_at: Time.utc(2026, 12, 30, 14, 0, 0))

        # 2026-12-31 23:59:59 in Japan
        travel_to Time.utc(2026, 12, 31, 14, 59, 59)
        get user_path(other_user)
        expect(Nokogiri::HTML5(response.body).at_css("article time").text).to eq("12月30日")

        # 2027-01-01 00:00 in Japan
        travel_to Time.utc(2026, 12, 31, 15, 0, 0)
        get user_path(other_user)
        expect(Nokogiri::HTML5(response.body).at_css("article time").text).to eq("2026年12月30日")
      end

      it "shows when the original post was written on edited posts and reposts, not when it was edited or reposted" do
        travel_to Time.utc(2027, 6, 15, 3, 0, 0)
        reposted_post = user.posts.create!(body: "リポストされたポスト", created_at: 5.hours.ago)
        Repost.create!(post: reposted_post, user: other_user, created_at: 1.minute.ago)
        other_user.posts.create!(body: "編集前の本文", created_at: 3.hours.ago).update!(body: "編集後の本文")

        get user_path(other_user)

        articles = Nokogiri::HTML5(response.body).css("article")
        rows = articles.map do |article|
          [ article.at_css(".post-body").text, article.at_css("time").text, article.text.include?("編集済み") ]
        end
        expect(rows).to eq([ [ "リポストされたポスト", "5時間前", false ], [ "編集後の本文", "3時間前", true ] ])
      end

      it "投稿が0件でも、リポストがあれば表示する" do
        user_post = user.posts.create!(body: "リポストされたポスト")
        Repost.create!(post: user_post, user: other_user)

        get user_path(other_user)

        page = Nokogiri::HTML5(response.body)
        expect(page.css(".post-body").map(&:text)).to eq([ "リポストされたポスト" ])
        expect(page.text).not_to include("まだ投稿がありません")
      end

      it "自分のポストが0件なら、まだ投稿がないことを表示する" do
        other_user.posts.create!(body: "他のユーザーのポスト")

        get user_path(user)

        page = Nokogiri::HTML5(response.body)
        expect(response).to have_http_status(:ok)
        expect(page.at_css("h1").text).to eq("ユーザ ##{user.id}")
        expect(page.text).to include("まだ投稿がありません")
        expect(page.css(".post-body")).to be_empty
      end

      it "存在しないユーザーには404を返す" do
        get user_path(User.maximum(:id) + 1)

        expect(response).to have_http_status(:not_found)
      end

      it "数値IDの末尾に文字が付いたURLには404を返す" do
        user_path = "#{user_path(user)}xyz"
        get user_path

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
