require "rails_helper"

RSpec.describe "/", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create_confirmed_user(email: "author@example.com") }
  let(:other_user) { create_confirmed_user(email: "other@example.com") }
  let(:page) { Nokogiri::HTML5(response.body) }

  describe "GET /" do
    it "未ログインならログインとサインアップの案内を表示し、フォームやポストを表示しない" do
      user.posts.create!(body: "ログインすると読める投稿")

      get root_path

      expect(page.at_css("textarea")).to be_nil
      expect(page.at_css("main > section")).to be_nil
      expect(page.at_css(".post-body")).to be_nil
      expect(page.at_css("a[href='#{new_user_session_path}']").text).to eq("ログイン")
      expect(page.at_css("a[href='#{new_user_registration_path}']").text).to eq("サインアップ")
    end

    it "ファビコンとホーム画面用のアイコンを /assets/ の画像として配信する" do
      get root_path

      icon_links = page.css("link[rel='icon'], link[rel='apple-touch-icon']")
      icons = icon_links.map { |link| [ link["rel"], link["href"] ] }
      expect(icons.map(&:first)).to contain_exactly("icon", "icon", "apple-touch-icon")

      icons.each do |_, url|
        expect(url).to start_with("/assets/")

        get url # rubocop:disable RailsX/RequestPathHelper -- Rails has no path helper for asset URLs.

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to start_with("image/")
      end
    end

    context "ログイン済みの場合" do
      before { sign_in user }

      it "全ユーザーのポストを日時とIDの降順で、投稿者の個別ページへのリンク付きで表示する" do
        same_time = 1.day.ago
        other_user.posts.create!(body: "同時刻の別ユーザーの投稿", created_at: same_time)
        user.posts.create!(body: "同時刻の自分の投稿", created_at: same_time)
        other_user.posts.create!(body: "最新の投稿")
        user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)

        get root_path

        timeline = page.at_css("main > section")
        expect(timeline).to be_present
        expect(page.at_css("form[action='#{posts_path(page: 1)}'] ~ section")).to eq(timeline)
        expect(timeline.css(".post-body").map(&:text)).to eq([
          "最新の投稿", "同時刻の自分の投稿", "同時刻の別ユーザーの投稿", "以前の投稿"
        ])
        expect(timeline.text).not_to include(user.email)
        expect(timeline.text).not_to include(other_user.email)
        expect(timeline.css("article").map { |article| article.at_css("a[href^='/users/']")&.[]("href") }).to eq([
          "/users/#{other_user.id}", "/users/#{user.id}", "/users/#{other_user.id}", "/users/#{user.id}"
        ])
        expect(timeline.css("a[href^='/users/']").map(&:text)).to eq([
          "ユーザ ##{other_user.id}", "ユーザ ##{user.id}", "ユーザ ##{other_user.id}", "ユーザ ##{user.id}"
        ])
      end

      it "shows a signed-in user on the home page how long ago each post was written, and its date once 24 hours have passed" do
        travel_to Time.utc(2027, 6, 15, 3, 0, 0)
        {
          "0秒前" => 0.seconds, "59秒前" => 59.seconds,
          "1分前" => 1.minute, "59分59秒前" => 1.hour - 1.second,
          "1時間前" => 1.hour, "23時間59分59秒前" => 24.hours - 1.second,
          "24時間前" => 24.hours
        }.each { |body, age| other_user.posts.create!(body: body, created_at: age.ago) }

        get root_path

        times = page.css("article").map { |article| [ article.at_css(".post-body").text, article.at_css("time")&.text ] }
        expect(times).to eq([
          [ "0秒前", "たった今" ], [ "59秒前", "たった今" ],
          [ "1分前", "1分前" ], [ "59分59秒前", "59分前" ],
          [ "1時間前", "1時間前" ], [ "23時間59分59秒前", "23時間前" ],
          [ "24時間前", "6月14日" ]
        ])
      end

      it "shows a signed-in user on the home page the date of each old post in Japan time, with the year if it is from before this year" do
        # 2027-01-02 00:00 in Japan
        travel_to Time.utc(2027, 1, 1, 15, 0, 0)
        other_user.posts.create!(body: "日本時間の元日0時", created_at: Time.utc(2026, 12, 31, 15, 0, 0))
        other_user.posts.create!(body: "日本時間の大晦日の終わり", created_at: Time.utc(2026, 12, 31, 14, 59, 59))
        other_user.posts.create!(body: "日本時間の1月2日0時", created_at: Time.utc(2026, 1, 1, 15, 0, 0))
        other_user.posts.create!(body: "日本時間の1月1日の終わり", created_at: Time.utc(2026, 1, 1, 14, 59, 59))

        get root_path

        times = page.css("article").map { |article| [ article.at_css(".post-body").text, article.at_css("time").text ] }
        expect(times).to eq([
          [ "日本時間の元日0時", "1月1日" ],
          [ "日本時間の大晦日の終わり", "2026年12月31日" ],
          [ "日本時間の1月2日0時", "2026年1月2日" ],
          [ "日本時間の1月1日の終わり", "2026年1月1日" ]
        ])
      end

      it "gives the exact time of each post on the home page in a form that programs can read" do
        other_user.posts.create!(body: "元日のポスト", created_at: Time.utc(2026, 12, 31, 15, 0, 0))

        get root_path

        expect(page.at_css("article time")["datetime"]).to eq("2027-01-01T00:00:00+09:00")
      end

      it "自分のポストにだけ編集リンクを表示する" do
        own_post = user.posts.create!(body: "元の本文", created_at: 1.year.ago)
        own_newer_post = user.posts.create!(body: "新しい自分の投稿")
        other_user.posts.create!(body: "別ユーザーの投稿")

        get root_path

        articles = page.css("main > section article")
        edit_links = articles.css(".post-actions a")
        expect(edit_links.map(&:text)).to eq([ "編集", "編集" ])
        expect(edit_links.map { |link| link["href"] }).to eq([
          edit_post_path(own_newer_post, return_to: root_path(page: 1)), edit_post_path(own_post, return_to: root_path(page: 1))
        ])
      end

      it "自分のポストすべてにだけ確認付きの削除フォームを表示する" do
        own_post = user.posts.create!(body: "削除する投稿")
        own_older_post = user.posts.create!(body: "以前の投稿", created_at: 1.day.ago)
        other_user.posts.create!(body: "別ユーザーの投稿")

        get root_path

        forms = page.css("main > section .post-actions form")
        expect(forms.map { |form| form["action"] }).to eq([
          post_path(own_post, return_to: root_path(page: 1)), post_path(own_older_post, return_to: root_path(page: 1))
        ])
        forms.each do |form|
          expect(form["method"]).to eq("post")
          expect(form.at_css('input[name="_method"]')["value"]).to eq("delete")
          expect(form["data-turbo-confirm"]).to eq("このポストを削除しますか？")
          expect(form.at_css('button[type="submit"]').text).to eq("削除")
        end
      end

      it "ポストが0件なら空の案内と投稿フォームを表示する" do
        get root_path

        expect(page.at_css(".timeline-tabs [aria-current='page']")&.text).to eq("すべて")
        expect(page.text).to include("表示できるポストはありません")
        expect(page.at_css("form[action='#{posts_path(page: 1)}'] textarea")).to be_present
      end

      it "ポストが0件でもログイン中のメールアドレスと、自分のページへのリンクを表示する" do
        get root_path

        expect(page.at_css("main").text).to include(user.email)
        expect(page.at_css("header a[href='/users/#{user.id}']")&.text).to eq("自分のページ")
      end

      it "36件のポストを1ページ目に35件、2ページ目に1件表示する" do
        36.times { |index| user.posts.create!(body: "ポスト#{index}") }

        get root_path

        expect(Nokogiri::HTML5(response.body).css(".post-body").size).to eq(35)

        get root_path(page: 2)

        expect(page.css(".post-body").size).to eq(1)
      end

      it "0件と35件ではページネーションを表示しない" do
        get root_path

        empty_page = Nokogiri::HTML5(response.body)
        expect(empty_page.css(".post-body")).to be_empty
        expect(empty_page.at_css("nav[aria-label='ポスト一覧のページネーション']")).to be_nil

        35.times { |index| user.posts.create!(body: "ポスト#{index}") }
        get root_path

        expect(page.css(".post-body").size).to eq(35)
        expect(page.at_css("nav[aria-label='ポスト一覧のページネーション']")).to be_nil
      end

      it "現在ページと省略記号を表示し、移動できるページへのリンクを表示する" do
        351.times { |index| other_user.posts.create!(body: "ポスト#{index}") }

        get root_path(page: 1)

        first_navigation = Nokogiri::HTML5(response.body).at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(first_navigation.css("a").map(&:text)).not_to include("前へ")

        get root_path(page: 6)

        navigation = Nokogiri::HTML5(response.body).at_css("main > section + nav[aria-label='ポスト一覧のページネーション']")
        expect(navigation.at_css("[aria-current='page']").text).to eq("6")
        expect(navigation.css("span[aria-hidden='true']").map(&:text)).to include("…")
        expect(navigation.at_css("a[rel='prev']")["href"]).to eq(root_path(page: 5))
        expect(navigation.at_css("a[rel='next']")["href"]).to eq(root_path(page: 7))
        expect(navigation.at_css("a[href='#{root_path(page: 1)}']").text).to eq("1")
        expect(navigation.at_css("a[href='#{root_path(page: 11)}']").text).to eq("11")

        get root_path(page: 11)

        expect(page.at_css("nav[aria-label='ポスト一覧のページネーション']").css("a").map(&:text)).not_to include("次へ")
      end
    end
  end
end
