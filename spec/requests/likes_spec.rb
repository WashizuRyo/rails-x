require "rails_helper"

RSpec.describe "ポストのいいね", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  def like_form(target_post)
    Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{target_post.id}/like']")
  end

  describe "/" do
    before { sign_in_as(user) }

    describe "いいねの追加・解除" do
      context "他のユーザーのポスト" do
        let!(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

        it "いいねを付けると、件数が1件増える" do
          get root_path
          expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("false")
          expect(like_form(other_user_post).at_css("button").text.strip).to eq("♡ 0")

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path

          expect(response).to have_http_status(:see_other)
          follow_redirect!
          expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("true")
          expect(like_form(other_user_post).at_css("button").text.strip).to eq("♥ 1")
        end

        it "いいねを取り消すと、件数が1件減る" do
          Like.create!(post: other_user_post, user: user)
          get root_path
          expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("true")
          expect(like_form(other_user_post).at_css("button").text.strip).to eq("♥ 1")

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path, params: { _method: like_form(other_user_post).at_css("input[name='_method']")["value"] }

          expect(response).to have_http_status(:see_other)
          follow_redirect!
          expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("false")
          expect(like_form(other_user_post).at_css("button").text.strip).to eq("♡ 0")
        end
      end

      context "自分のポスト" do
        let!(:user_post) { user.posts.create!(body: "いいねするポスト") }

        it "いいねを付けると、件数が1件増える" do
          get root_path
          expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("false")
          expect(like_form(user_post).at_css("button").text.strip).to eq("♡ 0")

          post_like_path = like_form(user_post)["action"]
          post post_like_path

          expect(response).to have_http_status(:see_other)
          follow_redirect!
          expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("true")
          expect(like_form(user_post).at_css("button").text.strip).to eq("♥ 1")
        end

        it "いいねを取り消すと、件数が1件減る" do
          Like.create!(post: user_post, user: user)
          get root_path
          expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("true")
          expect(like_form(user_post).at_css("button").text.strip).to eq("♥ 1")

          post_like_path = like_form(user_post)["action"]
          post post_like_path, params: { _method: like_form(user_post).at_css("input[name='_method']")["value"] }

          expect(response).to have_http_status(:see_other)
          follow_redirect!
          expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("false")
          expect(like_form(user_post).at_css("button").text.strip).to eq("♡ 0")
        end
      end
    end

    describe "いいね操作後のリダイレクト" do
      let(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

      before do
        other_user_post
        35.times { user.posts.create!(body: "新しいポスト") }
      end

      context "GET /?page=2" do
        it "いいねを付けても同じページに戻る" do
          get root_path(page: 2)

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path

          expect(response).to redirect_to("/?page=2")
        end

        it "いいねを取り消しても同じページに戻る" do
          Like.create!(post: other_user_post, user: user)
          get root_path(page: 2)

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path, params: { _method: like_form(other_user_post).at_css("input[name='_method']")["value"] }

          expect(response).to redirect_to("/?page=2")
        end
      end

      context "GET /?page=2&tab=following" do
        before { post user_follow_path(other_user) }

        it "いいねを付けても同じタブとページに戻る" do
          get root_path(page: 2, tab: "following")

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path

          expect(response).to redirect_to("/?page=2&tab=following")
        end

        it "いいねを取り消しても同じタブとページに戻る" do
          Like.create!(post: other_user_post, user: user)
          get root_path(page: 2, tab: "following")

          post_like_path = like_form(other_user_post)["action"]
          post post_like_path, params: { _method: like_form(other_user_post).at_css("input[name='_method']")["value"] }

          expect(response).to redirect_to("/?page=2&tab=following")
        end
      end
    end
  end

  describe "/users/:id" do
    before { sign_in_as(user) }

    context "他のユーザーのポスト" do
      let!(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、元のページに戻り件数が1件増える" do
        get user_path(other_user)
        expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("false")
        expect(like_form(other_user_post).at_css("button").text.strip).to eq("♡ 0")

        post_like_path = like_form(other_user_post)["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("true")
        expect(like_form(other_user_post).at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、元のページに戻り件数が1件減る" do
        Like.create!(post: other_user_post, user: user)
        get user_path(other_user)
        expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("true")
        expect(like_form(other_user_post).at_css("button").text.strip).to eq("♥ 1")

        post_like_path = like_form(other_user_post)["action"]
        post post_like_path, params: { _method: like_form(other_user_post).at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{other_user.id}")
        follow_redirect!
        expect(like_form(other_user_post).at_css("button")["aria-pressed"]).to eq("false")
        expect(like_form(other_user_post).at_css("button").text.strip).to eq("♡ 0")
      end
    end

    context "自分のポスト" do
      let!(:user_post) { user.posts.create!(body: "いいねするポスト") }

      it "いいねを付けると、元のページに戻り件数が1件増える" do
        get user_path(user)
        expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("false")
        expect(like_form(user_post).at_css("button").text.strip).to eq("♡ 0")

        post_like_path = like_form(user_post)["action"]
        post post_like_path

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("true")
        expect(like_form(user_post).at_css("button").text.strip).to eq("♥ 1")
      end

      it "いいねを取り消すと、元のページに戻り件数が1件減る" do
        Like.create!(post: user_post, user: user)
        get user_path(user)
        expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("true")
        expect(like_form(user_post).at_css("button").text.strip).to eq("♥ 1")

        post_like_path = like_form(user_post)["action"]
        post post_like_path, params: { _method: like_form(user_post).at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/users/#{user.id}")
        follow_redirect!
        expect(like_form(user_post).at_css("button")["aria-pressed"]).to eq("false")
        expect(like_form(user_post).at_css("button").text.strip).to eq("♡ 0")
      end
    end
  end

  describe "/posts/:post_id/like" do
    let(:other_user_post) { other_user.posts.create!(body: "いいねするポスト") }

    it "未ログインではいいねの追加も解除もできない" do
      post post_like_path(other_user_post)
      expect(response).to redirect_to("/users/sign_in")

      delete post_like_path(other_user_post)
      expect(response).to redirect_to("/users/sign_in")

      sign_in_as(user)
      get root_path
      expect(like_form(other_user_post).at_css("button").text.strip).to eq("♡ 0")
    end
  end
end
