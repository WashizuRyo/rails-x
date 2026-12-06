require "rails_helper"

RSpec.describe "フォロー中タイムライン", type: :request do
  let(:user) { User.create!(email: "reader@example.com", password: "password123") }
  let(:followed_user) { User.create!(email: "followed@example.com", password: "password123") }
  let(:follower) { User.create!(email: "follower@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:following_path) { root_path(timeline: "following") }

  def document
    Nokogiri::HTML5(response.body)
  end

  def post_bodies
    document.css(".post-body").map(&:text)
  end

  def pagination
    document.at_css("nav[aria-label='ポスト一覧のページネーション']")
  end

  it "未ログインならログイン・登録案内を表示する" do
    user.posts.create!(body: "ログイン後に読めるポスト")

    get following_path

    expect(document.at_css("a[href='#{new_user_session_path}']").text).to eq("ログイン")
    expect(document.at_css("a[href='#{new_user_registration_path}']").text).to eq("サインアップ")
    expect(post_bodies).to be_empty
    expect(document.at_css("textarea")).to be_nil
    expect(document.at_css("a[href='#{following_path}']")).to be_nil
  end

  context "ログイン済みの場合" do
    before do
      post user_session_path, params: { user: { email: user.email, password: "password123" } }
    end

    it "全件から切り替えると、自分とフォロー先のポストを日時とIDの降順で表示する" do
      user.outgoing_follows.create!(followed: followed_user)
      follower.outgoing_follows.create!(followed: user)
      same_time = 1.day.ago
      followed_user.posts.create!(body: "古いポスト", created_at: 2.days.ago)
      followed_user.posts.create!(body: "フォロー先のポスト", created_at: same_time)
      user.posts.create!(body: "自分のポスト", created_at: same_time)
      followed_user.posts.create!(body: "最新のポスト")
      follower.posts.create!(body: "フォロワーのポスト")
      other_user.posts.create!(body: "対象外のポスト")

      get root_path

      expect(post_bodies).to include("フォロワーのポスト", "対象外のポスト")
      expect(document.at_css("a[aria-current='page']")&.text).to eq("すべて")
      following_link = document.at_css("a[href='#{following_path}']")
      expect(following_link&.text).to eq("フォロー中")

      get following_link["href"]

      expect(document.at_css("a[aria-current='page']")&.text).to eq("フォロー中")
      expect(post_bodies).to eq([ "最新のポスト", "自分のポスト", "フォロー先のポスト", "古いポスト" ])
    end

    it "フォロー前のポストも表示し、解除すると自分のポストだけを表示する" do
      followed_user.posts.create!(body: "フォロー前のポスト", created_at: 1.day.ago)
      user.posts.create!(body: "自分のポスト")

      post user_follow_path(followed_user)
      expect(response).to have_http_status(:see_other)
      get following_path
      expect(post_bodies).to eq([ "自分のポスト", "フォロー前のポスト" ])

      delete user_follow_path(followed_user)
      expect(response).to have_http_status(:see_other)
      get following_path
      expect(post_bodies).to eq([ "自分のポスト" ])
    end

    it "対象が0件なら空の案内と投稿フォームを表示する" do
      other_user.posts.create!(body: "対象外のポスト")

      get following_path

      expect(post_bodies).to be_empty
      expect(document.text).to include("表示できるツイートはありません")
      expect(document.at_css("form[action='#{posts_path}'] textarea")).to be_present
      expect(pagination).to be_nil
    end

    it "対象のポストだけを35件ずつ表示し、ページ送りでタブを保持する" do
      other_user.posts.create!(body: "対象外のポスト")
      35.times { |index| user.posts.create!(body: "自分のポスト#{index}") }

      get following_path

      expect(post_bodies.size).to eq(35)
      expect(pagination).to be_nil

      oldest_post = user.posts.create!(body: "最古のポスト", created_at: 1.day.ago)
      get following_path

      second_page = root_path(timeline: "following", page: 2)
      next_link = pagination.at_css("a[rel='next']")
      expect(next_link["href"]).to eq(second_page)
      expect(pagination.at_css("a[href='#{second_page}']").text).to eq("2")
      expect(post_bodies.size).to eq(35)

      get next_link["href"]
      expect(post_bodies).to eq([ oldest_post.body ])

      get second_page
      expect(post_bodies).to eq([ oldest_post.body ])
      expect(pagination.at_css("[aria-current='page']").text).to eq("2")
      expect(pagination.at_css("a[rel='prev']")["href"]).to eq(root_path(timeline: "following", page: 1))
      expect(document.at_css("nav[aria-label='タイムライン'] a[href='/']").text).to eq("すべて")

      get root_path(page: 2)

      expect(document.at_css("nav[aria-label='タイムライン'] a[href='#{following_path}']").text).to eq("フォロー中")
    end

    context "フォロー中の2ページ目から操作する場合" do
      let(:second_page) { root_path(timeline: "following", page: 2) }
      let(:older_post) { user.posts.create!(body: "編集・削除できるポスト", created_at: 1.day.ago) }

      before do
        older_post
        user.outgoing_follows.create!(followed: followed_user)
        35.times { |index| followed_user.posts.create!(body: "フォロー先のポスト#{index}") }
        get second_page
      end

      def composer_params(body)
        form = document.at_css("form[action='#{posts_path}']")
        timeline = form.at_css("input[name='timeline']")&.[]("value")
        page = form.at_css("input[name='page']")&.[]("value")
        { timeline: timeline, page: page, post: { body: body } }
      end

      it "投稿するとフォロー中の1ページ目に戻る" do
        post posts_path, params: composer_params("新しいポスト")

        expect(response).to redirect_to(following_path)
        follow_redirect!
        expect(pagination.at_css("[aria-current='page']").text).to eq("1")
        expect(post_bodies.first).to eq("新しいポスト")
      end

      it "投稿エラー時はフォロー中の2ページ目に入力とエラーを表示する" do
        body = "あ" * 281

        post posts_path, params: composer_params(body)

        expect(response).to have_http_status(:unprocessable_content)
        expect(document.at_css("a[aria-current='page']").text).to eq("フォロー中")
        expect(pagination.at_css("[aria-current='page']").text).to eq("2")
        expect(post_bodies).to eq([ older_post.body ])
        expect(document.at_css("textarea").text).to eq(body)
        expect(document.at_css("#post-body-errors").text).to include("280文字以内")
        expect(composer_params(body)).to include(timeline: "following", page: "2")
      end

      it "編集のキャンセル先と保存後の戻り先にフォロー中のページを保持する" do
        get document.at_css(".post-actions a")["href"]

        expect(document.at_css("a[href='#{second_page}']")&.text).to eq("キャンセル")
        patch document.at_css("form:has(textarea)")["action"], params: { post: { body: "変更後" } }

        expect(response).to redirect_to(second_page)
        follow_redirect!
        expect(post_bodies).to eq([ "変更後" ])
      end

      it "最後のページのポストを削除するとフォロー中の最終ページに戻る" do
        delete document.at_css(".post-actions form")["action"]

        expect(response).to redirect_to(second_page)
        follow_redirect!
        expect(document.at_css("a[aria-current='page']").text).to eq("フォロー中")
        expect(post_bodies.size).to eq(35)
        expect(post_bodies).not_to include(older_post.body)
        expect(pagination).to be_nil
      end
    end
  end
end
