require "rails_helper"

RSpec.describe "/", type: :request do
  let(:user) { User.create!(email: "author@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:page) { Nokogiri::HTML5(response.body) }

  context "未ログインの場合" do
    it "ログインとサインアップの案内を表示し、フォームやポストを表示しない" do
      user.posts.create!(body: "ログインすると読める投稿")

      get root_path

      expect(page.at_css("textarea")).to be_nil
      expect(page.at_css("main > section")).to be_nil
      expect(page.at_css(".post-body")).to be_nil
      expect(page.at_css("a[href='#{new_user_session_path}']").text).to eq("ログイン")
      expect(page.at_css("a[href='#{new_user_registration_path}']").text).to eq("サインアップ")
    end
  end

  context "ログイン済みの場合" do
    before do
      post user_session_path, params: { user: { email: user.email, password: "password123" } }
    end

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

    it "すべてのタブでポストが0件なら空の案内と投稿フォームを表示する" do
      get root_path

      expect(page.at_css(".timeline-tabs [aria-current='page']")&.text).to eq("すべて")
      expect(page.text).to include("表示できるツイートはありません")
      expect(page.at_css("form[action='#{posts_path(page: 1)}'] textarea")).to be_present
    end

    it "ポストが0件でもログイン表示の横に自分のページへのリンクを表示する" do
      get root_path

      link = page.at_css("p a[href='/users/#{user.id}']")
      expect(link&.text).to eq("自分のページ")
      expect(link.parent.text).to include(user.email)
    end

    describe "ホームのページネーション" do
      let(:pagination_selector) { "nav[aria-label='ポスト一覧のページネーション']" }

      it "36件のポストを1ページ目に35件、2ページ目に1件表示する" do
        36.times { |index| user.posts.create!(body: "ポスト#{index}") }

        get root_path

        expect(Nokogiri::HTML5(response.body).css(".post-body").size).to eq(35)

        get root_path(page: 2)

        expect(page.css(".post-body").size).to eq(1)
      end

      it "0件と35件ではページネーションを表示しない" do
        get root_path(page: 99)

        empty_page = Nokogiri::HTML5(response.body)
        expect(empty_page.css(".post-body")).to be_empty
        expect(empty_page.at_css(pagination_selector)).to be_nil

        35.times { |index| user.posts.create!(body: "ポスト#{index}") }
        get root_path

        expect(page.css(".post-body").size).to eq(35)
        expect(page.at_css(pagination_selector)).to be_nil
      end

      it "現在ページと省略記号を表示し、移動できるページへのリンクを表示する" do
        351.times { |index| other_user.posts.create!(body: "ポスト#{index}") }

        get root_path(page: 1)

        first_navigation = Nokogiri::HTML5(response.body).at_css(pagination_selector)
        expect(first_navigation.css("a").map(&:text)).not_to include("前へ")

        get root_path(page: 6)

        navigation = Nokogiri::HTML5(response.body).at_css("main > section + #{pagination_selector}")
        expect(navigation.at_css("[aria-current='page']").text).to eq("6")
        expect(navigation.css("span[aria-hidden='true']").map(&:text)).to include("…")
        expect(navigation.at_css("a[rel='prev']")["href"]).to eq(root_path(page: 5))
        expect(navigation.at_css("a[rel='next']")["href"]).to eq(root_path(page: 7))
        expect(navigation.at_css("a[href='#{root_path(page: 1)}']").text).to eq("1")
        expect(navigation.at_css("a[href='#{root_path(page: 11)}']").text).to eq("11")

        get root_path(page: 11)

        expect(page.at_css(pagination_selector).css("a").map(&:text)).not_to include("次へ")
      end
    end
  end
end
