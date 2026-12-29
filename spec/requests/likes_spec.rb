require "rails_helper"

RSpec.describe "ポストのいいね", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  describe "POST /posts/:post_id/like" do
    context "未ログインの場合" do
      it "いいねを付けられず、ログイン画面へ移動する" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")

        post post_like_path(other_user_post)
        expect(response).to redirect_to("/users/sign_in")

        sign_in user
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button").text.strip).to eq("0")
      end
    end

    context "ログイン済みの場合" do
      before { sign_in user }

      it "ホームで他のユーザーのポストにいいねを付けると、件数が1件増える" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "ホームで自分のポストにいいねを付けると、件数が1件増える" do
        user_post = user.posts.create!(body: "いいねするポスト")
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "ホームの2ページ目でいいねを付けると、同じページに戻る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        35.times { user.posts.create!(body: "新しいポスト") }
        get root_path(page: 2)

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path

        expect(response).to redirect_to("/?page=2")
      end

      it "フォロー中タブの2ページ目でいいねを付けると、同じタブとページに戻る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        35.times { user.posts.create!(body: "新しいポスト") }
        post user_follow_path(other_user)
        get root_path(page: 2, tab: "following")

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path

        expect(response).to redirect_to("/?page=2&tab=following")
      end

      it "プロフィールで他のユーザーのポストにいいねを付けると、元のページに戻り件数が1件増える" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "プロフィールで自分のポストにいいねを付けると、元のページに戻り件数が1件増える" do
        user_post = user.posts.create!(body: "いいねするポスト")
        get user_path(user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")

        post_like_path = form["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "同じポストに2回いいねを送っても、件数は1件のままになる" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")

        2.times do
          post post_like_path(other_user_post)
          expect(response).to have_http_status(:see_other)
        end

        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end
    end
  end

  describe "DELETE /posts/:post_id/like" do
    context "未ログインの場合" do
      it "いいねを取り消せず、ログイン画面へ移動する" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        Like.create!(post: other_user_post, user: user)

        delete post_like_path(other_user_post)
        expect(response).to redirect_to("/users/sign_in")

        sign_in user
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button").text.strip).to eq("1")
      end
    end

    context "ログイン済みの場合" do
      before { sign_in user }

      it "ホームで他のユーザーのポストのいいねを取り消すと、件数が1件減る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        Like.create!(post: other_user_post, user: user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end

      it "ホームで自分のポストのいいねを取り消すと、件数が1件減る" do
        user_post = user.posts.create!(body: "いいねするポスト")
        Like.create!(post: user_post, user: user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end

      it "ホームの2ページ目でいいねを取り消すと、同じページに戻る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        35.times { user.posts.create!(body: "新しいポスト") }
        Like.create!(post: other_user_post, user: user)
        get root_path(page: 2)

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/?page=2")
      end

      it "フォロー中タブの2ページ目でいいねを取り消すと、同じタブとページに戻る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        35.times { user.posts.create!(body: "新しいポスト") }
        post user_follow_path(other_user)
        Like.create!(post: other_user_post, user: user)
        get root_path(page: 2, tab: "following")

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/?page=2&tab=following")
      end

      it "プロフィールで他のユーザーのポストのいいねを取り消すと、元のページに戻り件数が1件減る" do
        other_user_post = other_user.posts.create!(body: "いいねするポスト")
        Like.create!(post: other_user_post, user: user)
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end

      it "プロフィールで自分のポストのいいねを取り消すと、元のページに戻り件数が1件減る" do
        user_post = user.posts.create!(body: "いいねするポスト")
        Like.create!(post: user_post, user: user)
        get user_path(user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")

        post_like_path = form["action"]
        post post_like_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/like']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end
    end
  end
end
