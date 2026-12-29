require "rails_helper"

RSpec.describe "フォロー中タブ", type: :request do
  let(:current_user) { User.create!(email: "reader@example.com", password: "password123") }
  let(:followed_user) { User.create!(email: "followed@example.com", password: "password123") }
  let(:follower) { User.create!(email: "follower@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  describe "GET /" do
    it "未ログインならログイン・登録案内を表示する" do
      current_user.posts.create!(body: "ログイン後に読めるポスト")

      get root_path(tab: "following")

      document = Nokogiri::HTML5(response.body)
      expect(document.at_css("a[href='#{new_user_session_path}']").text).to eq("ログイン")
      expect(document.at_css("a[href='#{new_user_registration_path}']").text).to eq("サインアップ")
      expect(document.css(".post-body")).to be_empty
      expect(document.at_css("textarea")).to be_nil
      expect(document.at_css("a[href='/?tab=following']")).to be_nil
    end

    context "フォロー中タブの表示" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
      end

      it "フォロー中タブへのリンクを表示する" do
        get root_path

        document = Nokogiri::HTML5(response.body)
        following_link = document.at_css("a[href='#{root_path(tab: 'following')}']")
        expect(following_link&.text).to eq("フォロー中")
      end

      it "自分とフォロー先のポストだけを日時とIDの降順で表示する" do
        current_user.outgoing_follows.create!(followed: followed_user)
        follower.outgoing_follows.create!(followed: current_user)
        same_time = 1.day.ago
        followed_user.posts.create!(body: "古いポスト", created_at: 2.days.ago)
        followed_user.posts.create!(body: "フォロー先のポスト", created_at: same_time)
        current_user.posts.create!(body: "自分のポスト", created_at: same_time)
        followed_user.posts.create!(body: "最新のポスト")
        follower.posts.create!(body: "フォロワーのポスト")
        other_user.posts.create!(body: "対象外のポスト")

        get root_path(tab: "following")

        document = Nokogiri::HTML5(response.body)
        expect(document.at_css("a[aria-current='page']")&.text).to eq("フォロー中")
        expect(document.css(".post-body").map(&:text)).to eq([ "最新のポスト", "自分のポスト", "フォロー先のポスト", "古いポスト" ])
      end

      it "リポストの行にだけ、リポストしたユーザーとプロフィールへのリンクを表示する" do
        current_user.outgoing_follows.create!(followed: followed_user)
        reposted_post = other_user.posts.create!(body: "リポストされたポスト")
        followed_user.posts.create!(body: "フォロー先のポスト", created_at: 3.hours.ago)
        Repost.create!(post: reposted_post, user: followed_user, created_at: 2.hours.ago)
        Repost.create!(post: reposted_post, user: current_user, created_at: 1.hour.ago)

        get root_path(tab: "following")

        articles = Nokogiri::HTML5(response.body).css("article")
        expect(articles.map { |article| article.at_css(".post-body").text }).to eq([
          "リポストされたポスト", "リポストされたポスト", "フォロー先のポスト"
        ])
        expect(articles.map { |article| article.at_css(".repost-label")&.text&.strip }).to eq([
          "リポスト済み", "ユーザ ##{followed_user.id} がリポスト", nil
        ])
        expect(articles.map { |article| article.at_css("a.repost-label")&.[]("href") }).to eq([
          "/users/#{current_user.id}", "/users/#{followed_user.id}", nil
        ])
      end

      it "フォローする前に投稿されたポストも表示する" do
        followed_user.posts.create!(body: "フォロー前のポスト", created_at: 1.day.ago)
        current_user.posts.create!(body: "自分のポスト")

        post user_follow_path(followed_user)
        expect(response).to have_http_status(:see_other)
        get root_path(tab: "following")
        document = Nokogiri::HTML5(response.body)
        expect(document.css(".post-body").map(&:text)).to eq([ "自分のポスト", "フォロー前のポスト" ])
      end

      it "対象のポストが0件なら空の案内と投稿フォームを表示する" do
        other_user.posts.create!(body: "対象外のポスト")

        get root_path(tab: "following")

        document = Nokogiri::HTML5(response.body)
        expect(document.css(".post-body")).to be_empty
        expect(document.text).to include("表示できるポストはありません")
        expect(document.at_css("form[action='#{posts_path(tab: 'following', page: 1)}'] textarea")).to be_present
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination).to be_nil
      end

      it "1ページに対象のポストを最大35件表示する" do
        other_user.posts.create!(body: "対象外のポスト")
        35.times { |index| current_user.posts.create!(body: "自分のポスト#{index}") }
        oldest_post = current_user.posts.create!(body: "最古のポスト", created_at: 1.day.ago)

        get root_path(tab: "following")

        document = Nokogiri::HTML5(response.body)
        post_bodies = document.css(".post-body").map(&:text)
        expect(post_bodies.size).to eq(35)
        expect(post_bodies).not_to include("対象外のポスト", oldest_post.body)

        get root_path(tab: "following", page: 2)

        document = Nokogiri::HTML5(response.body)
        expect(document.css(".post-body").map(&:text)).to eq([ "最古のポスト" ])
      end

      it "ナビゲーションにフォロー中タブの2ページ目へのリンクを表示する" do
        other_user.posts.create!(body: "対象外のポスト")
        35.times { |index| current_user.posts.create!(body: "自分のポスト#{index}") }

        get root_path(tab: "following")

        document = Nokogiri::HTML5(response.body)
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination).to be_nil

        current_user.posts.create!(body: "最古のポスト", created_at: 1.day.ago)
        get root_path(tab: "following")

        second_page = root_path(tab: "following", page: 2)
        document = Nokogiri::HTML5(response.body)
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        root_path = pagination.at_css("a[rel='next']")["href"]
        expect(root_path).to eq(second_page)
        expect(pagination.at_css("a[href='#{second_page}']").text).to eq("2")

        get root_path

        document = Nokogiri::HTML5(response.body)
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination.at_css("[aria-current='page']").text).to eq("2")
        expect(pagination.at_css("a[rel='prev']")["href"]).to eq(root_path(tab: "following", page: 1))
        expect(document.at_css("nav[aria-label='タイムライン'] a[href='/']").text).to eq("すべて")
      end
    end
  end

  describe "POST /posts" do
    context "フォロー中タブの2ページ目から操作する場合" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
        current_user.posts.create!(body: "編集・削除できるポスト", created_at: 1.day.ago)
        current_user.outgoing_follows.create!(followed: followed_user)
        35.times { |index| followed_user.posts.create!(body: "フォロー先のポスト#{index}") }
        get root_path(page: 2, tab: "following")
      end

      it "投稿するとフォロー中の1ページ目に戻る" do
        document = Nokogiri::HTML5(response.body)
        posts_path = document.at_css("form:has(textarea)")["action"]
        expect(posts_path).to eq(posts_path(tab: "following", page: 2))
        post posts_path, params: { post: { body: "新しいポスト" } }

        expect(response).to redirect_to("/?tab=following")
        follow_redirect!
        document = Nokogiri::HTML5(response.body)
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination.at_css("[aria-current='page']").text).to eq("1")
        expect(document.css(".post-body").map(&:text).first).to eq("新しいポスト")
      end

      it "投稿エラー時はフォロー中の2ページ目に入力とエラーを表示する" do
        body = "あ" * 281

        document = Nokogiri::HTML5(response.body)
        posts_path = document.at_css("form:has(textarea)")["action"]
        post posts_path, params: { post: { body: body } }

        expect(response).to have_http_status(:unprocessable_content)
        document = Nokogiri::HTML5(response.body)
        expect(document.at_css("a[aria-current='page']").text).to eq("フォロー中")
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination.at_css("[aria-current='page']").text).to eq("2")
        expect(document.css(".post-body").map(&:text)).to eq([ "編集・削除できるポスト" ])
        expect(document.at_css("textarea").text).to eq(body)
        expect(document.at_css("#post-body-errors").text).to include("280文字以内")
        expect(document.at_css("form:has(textarea)")["action"]).to eq(posts_path(tab: "following", page: 2))
      end
    end
  end

  describe "GET /posts/:id/edit" do
    context "フォロー中タブの2ページ目から操作する場合" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
        current_user.posts.create!(body: "編集・削除できるポスト", created_at: 1.day.ago)
        current_user.outgoing_follows.create!(followed: followed_user)
        35.times { |index| followed_user.posts.create!(body: "フォロー先のポスト#{index}") }
        get root_path(page: 2, tab: "following")
      end

      it "編集のキャンセル先にフォロー中タブの2ページ目を指定する" do
        document = Nokogiri::HTML5(response.body)
        edit_post_path = document.at_css(".post-actions a")["href"]
        get edit_post_path

        document = Nokogiri::HTML5(response.body)
        expect(document.at_css("a[href='/?page=2&tab=following']")&.text).to eq("キャンセル")
      end
    end
  end

  describe "PATCH /posts/:id" do
    context "フォロー中タブの2ページ目から操作する場合" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
        current_user.posts.create!(body: "編集・削除できるポスト", created_at: 1.day.ago)
        current_user.outgoing_follows.create!(followed: followed_user)
        35.times { |index| followed_user.posts.create!(body: "フォロー先のポスト#{index}") }
        get root_path(page: 2, tab: "following")
      end

      it "編集を保存するとフォロー中タブの2ページ目に戻る" do
        document = Nokogiri::HTML5(response.body)
        edit_post_path = document.at_css(".post-actions a")["href"]
        get edit_post_path

        document = Nokogiri::HTML5(response.body)
        post_path = document.at_css("form:has(textarea)")["action"]
        patch post_path, params: { post: { body: "変更後" } }

        expect(response).to redirect_to("/?page=2&tab=following")
        follow_redirect!
        document = Nokogiri::HTML5(response.body)
        expect(document.css(".post-body").map(&:text)).to eq([ "変更後" ])
      end
    end
  end

  describe "DELETE /posts/:id" do
    context "フォロー中タブの2ページ目から操作する場合" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
        current_user.posts.create!(body: "編集・削除できるポスト", created_at: 1.day.ago)
        current_user.outgoing_follows.create!(followed: followed_user)
        35.times { |index| followed_user.posts.create!(body: "フォロー先のポスト#{index}") }
        get root_path(page: 2, tab: "following")
      end

      it "最後のページのポストを削除するとフォロー中の最終ページに戻る" do
        document = Nokogiri::HTML5(response.body)
        post_path = document.at_css(".post-actions form")["action"]
        delete post_path

        expect(response).to redirect_to("/?page=2&tab=following")
        follow_redirect!
        document = Nokogiri::HTML5(response.body)
        expect(document.at_css("a[aria-current='page']").text).to eq("フォロー中")
        expect(document.css(".post-body").size).to eq(35)
        expect(document.css(".post-body").map(&:text)).not_to include("編集・削除できるポスト")
        pagination = document.at_css("nav[aria-label='ポスト一覧のページネーション']")
        expect(pagination).to be_nil
      end
    end
  end

  describe "DELETE /users/:user_id/follow" do
    context "フォロー中タブの表示" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
      end

      it "フォローを解除すると、そのユーザーのポストを表示しなくなる" do
        current_user.outgoing_follows.create!(followed: followed_user)
        followed_user.posts.create!(body: "フォロー先のポスト")
        current_user.posts.create!(body: "自分のポスト")

        delete user_follow_path(followed_user)
        expect(response).to have_http_status(:see_other)
        get root_path(tab: "following")
        document = Nokogiri::HTML5(response.body)
        expect(document.css(".post-body").map(&:text)).to eq([ "自分のポスト" ])
      end
    end
  end

  describe "DELETE /posts/:post_id/repost" do
    context "フォロー中タブの表示" do
      before do
        post user_session_path, params: { user: { email: current_user.email, password: "password123" } }
      end

      it "自分のリポストを取り消すと、その行だけを表示しなくなる" do
        current_user.outgoing_follows.create!(followed: followed_user)
        reposted_post = followed_user.posts.create!(body: "リポストされたポスト", created_at: 3.hours.ago)
        Repost.create!(post: reposted_post, user: followed_user, created_at: 2.hours.ago)
        Repost.create!(post: reposted_post, user: current_user, created_at: 1.hour.ago)

        delete post_repost_path(reposted_post)
        get root_path(tab: "following")

        articles = Nokogiri::HTML5(response.body).css("article")
        expect(articles.map { |article| article.at_css(".repost-label")&.text&.strip }).to eq([
          "ユーザ ##{followed_user.id} がリポスト", nil
        ])
      end
    end
  end
end
