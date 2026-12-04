require "rails_helper"

RSpec.describe "投稿", type: :request do
  let(:user) { User.create!(email: "author@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:page) { Nokogiri::HTML5(response.body) }

  it "未ログインではフォームを表示せず、投稿するとログイン画面へ移動する" do
    get root_path
    expect(page.at_css("textarea")).to be_nil

    expect {
      post "/posts", params: { post: { body: "未ログインの投稿" } }
    }.not_to change { user.posts.count }

    expect(response).to redirect_to(new_user_session_path)
  end

  it "未ログインで削除するとポストが残り、ログイン画面へ移動する" do
    own_post = user.posts.create!(body: "未ログイン時に残る投稿")

    expect {
      delete "/posts/#{own_post.id}"
    }.not_to change { user.posts.count }

    expect(response).to redirect_to(new_user_session_path)
  end

  context "ログイン済みの場合" do
    before do
      post user_session_path, params: { user: { email: user.email, password: "password123" } }
    end

    it "ログイン中のユーザーの投稿として本文を保存し、成功メッセージと本文、空のフォームを表示する" do
      body = "  日本語😀 https://example.com\n<script>alert(1)</script>  \n"

      expect {
        post "/posts", params: { post: { body: body, user_id: other_user.id } }
      }.to change { user.posts.count }.by(1)

      expect(other_user.posts).to be_empty
      expect(user.posts.last.body).to eq(body)
      expect(response).to redirect_to(root_path)

      follow_redirect!
      expect(page.at_css('[role="status"]').text).to eq("ポストしました。")
      expect(page.at_css("textarea").text).to eq("")
      expect(page.at_css(".post-body").text).to eq(body)
      expect(page.at_css(".post-body script")).to be_nil

      expect { get root_path }.not_to change { user.posts.count }
      reloaded_page = Nokogiri::HTML5(response.body)
      expect(reloaded_page.at_css(".post-body").text).to eq(body)
    end

    it "ログイン中のユーザーの最新投稿1件だけを表示する" do
      user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
      user.posts.create!(body: "自分の最新投稿", created_at: 1.day.ago)
      other_user.posts.create!(body: "別ユーザーの投稿")

      get root_path

      expect(page.css(".post-body").map(&:text)).to eq([ "自分の最新投稿" ])
    end

    { "空欄" => "", "空白・改行のみ" => " \n\t　" }.each do |kind, body|
      it "本文が#{kind}の場合は保存せず、入力欄の近くにエラーを表示する" do
        expect {
          post "/posts", params: { post: { body: body } }
        }.not_to change { user.posts.count }

        expect(response).to have_http_status(422)
        textarea = page.at_css("textarea")
        expect(textarea.text).to eq(body)
        expect(page.at_css("#post-body-errors").text).to include("本文を入力してください")
      end
    end

    it "本文が280文字なら保存できる" do
      body = "あ" * 280

      expect {
        post "/posts", params: { post: { body: body } }
      }.to change { user.posts.count }.by(1)

      expect(user.posts.last.body).to eq(body)
      expect(response).to redirect_to(root_path)
    end

    it "本文が281文字なら保存できない" do
      body = "あ" * 281

      expect {
        post "/posts", params: { post: { body: body } }
      }.not_to change { user.posts.count }

      expect(response).to have_http_status(422)
      expect(page.at_css("textarea").text).to eq(body)
      expect(page.at_css("#post-body-errors").text).to include("280文字以内")
    end

    describe "ポストの削除" do
      let!(:own_post) { user.posts.create!(body: "削除する投稿") }

      it "最新の自分のポストを対象にした確認付きの削除フォームを表示する" do
        user.posts.create!(body: "以前の投稿", created_at: 1.day.ago)
        other_user.posts.create!(body: "別ユーザーの投稿")

        get root_path

        form = page.at_css('section[aria-labelledby="latest-post-heading"] form')
        expect(form).to be_present
        expect(form["action"]).to eq("/posts/#{own_post.id}")
        expect(form["method"]).to eq("post")
        expect(form.at_css('input[name="_method"]')["value"]).to eq("delete")
        expect(form["data-turbo-confirm"]).to eq("このポストを削除しますか？")
        expect(form.at_css('button[type="submit"]').text).to eq("削除")
      end

      it "最新ポストを削除し、303でホームに戻って通知と次に新しいポストを表示する" do
        user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
        user.posts.create!(body: "次に新しい投稿", created_at: 1.day.ago)

        expect {
          delete "/posts/#{own_post.id}"
        }.to change { user.posts.count }.by(-1)

        expect(Post.exists?(own_post.id)).to be(false)
        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(page.at_css('[role="status"]').text).to eq("ポストを削除しました。")
        expect(page.css(".post-body").map(&:text)).to eq([ "次に新しい投稿" ])

        get root_path
        expect(Nokogiri::HTML5(response.body).css(".post-body").map(&:text)).to eq([ "次に新しい投稿" ])
      end

      it "最後の自分のポストを削除すると、ホームの最新ポスト欄が消える" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        delete "/posts/#{own_post.id}"

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        expect(page.at_css("#latest-post-heading")).to be_nil
        expect(user.posts.reload).to be_empty
        expect(Post.exists?(other_post.id)).to be(true)
      end

      it "画面表示後に新しいポストが作成されても、表示時のIDのポストだけを削除する" do
        get root_path
        action = page.at_css('section[aria-labelledby="latest-post-heading"] form')["action"]
        newer_post = user.posts.create!(body: "別タブで作成した投稿", created_at: own_post.created_at + 1.second)

        post action, params: { _method: "delete" }

        expect(response).to have_http_status(:see_other)
        expect(Post.exists?(own_post.id)).to be(false)
        expect(Post.exists?(newer_post.id)).to be(true)
        follow_redirect!
        expect(Nokogiri::HTML5(response.body).at_css(".post-body").text).to eq(newer_post.body)
      end

      it "他人のポストを削除せず、404を返す" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        expect {
          delete "/posts/#{other_post.id}"
        }.not_to change(Post, :count)

        expect(response).to have_http_status(:not_found)
      end

      it "存在しないIDには404を返し、既存のポストを残す" do
        expect {
          delete "/posts/0"
        }.not_to change(Post, :count)

        expect(response).to have_http_status(:not_found)
      end

      it "削除済みのIDには404を返し、他のポストを残す" do
        remaining_post = user.posts.create!(body: "残す投稿")
        delete "/posts/#{own_post.id}"
        expect(response).to have_http_status(:see_other)

        delete "/posts/#{own_post.id}"

        expect(response).to have_http_status(:not_found)
        expect(Post.exists?(remaining_post.id)).to be(true)
      end
    end
  end
end
