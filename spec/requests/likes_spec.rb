require "rails_helper"

RSpec.describe "ポストのいいね", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  describe "GET /" do
    before { sign_in_as(user) }

    context "他のユーザーのポスト" do
      let!(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、件数が1件増える" do
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、件数が1件減る" do
        Like.create!(post: other_user_post, user: user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")
      end
    end

    context "自分のポスト" do
      let!(:user_post) { user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、件数が1件増える" do
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、件数が1件減る" do
        Like.create!(post: user_post, user: user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")
      end
    end

    context "いいね操作後のリダイレクト" do
      let!(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

      before do
        35.times { user.posts.create!(body: "新しいポスト") }
      end

      it "2ページ目でいいねを付けると同じページに戻る" do
        get root_path(page: 2)

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path

        expect(response).to redirect_to("/?page=2")
      end

      it "2ページ目でいいねを取り消すと同じページに戻る" do
        Like.create!(post: other_user_post, user: user)
        get root_path(page: 2)

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/?page=2")
      end

      it "フォロー中タブの2ページ目でいいねを付けると同じタブとページに戻る" do
        post user_follow_path(other_user)
        get root_path(page: 2, tab: "following")

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path

        expect(response).to redirect_to("/?page=2&tab=following")
      end

      it "フォロー中タブの2ページ目でいいねを取り消すと同じタブとページに戻る" do
        post user_follow_path(other_user)
        Like.create!(post: other_user_post, user: user)
        get root_path(page: 2, tab: "following")

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/?page=2&tab=following")
      end
    end
  end

  describe "GET /users/:id" do
    before { sign_in_as(user) }

    context "他のユーザーのポスト" do
      let!(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、元のページに戻り件数が1件増える" do
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、元のページに戻り件数が1件減る" do
        Like.create!(post: other_user_post, user: user)
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")
      end
    end

    context "自分のポスト" do
      let!(:user_post) { user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、元のページに戻り件数が1件増える" do
        get user_path(user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、元のページに戻り件数が1件減る" do
        Like.create!(post: user_post, user: user)
        get user_path(user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("♥ 1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("♡ 0")
      end
    end
  end

  describe "POST /posts/:post_id/like" do
    let(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

    it "未ログインではいいねの追加も解除もできない" do
      post post_like_path(other_user_post)
      expect(response).to redirect_to("/users/sign_in")

      delete post_like_path(other_user_post)
      expect(response).to redirect_to("/users/sign_in")

      sign_in_as(user)
      get root_path
      form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
      expect(form.at_css("button").text.strip).to eq("♡ 0")
    end
  end
end
