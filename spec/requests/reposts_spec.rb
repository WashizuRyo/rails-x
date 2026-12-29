require "rails_helper"

RSpec.describe "ポストのリポスト", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let!(:other_user_post) { other_user.posts.create!(body: "リポストするポスト") }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  describe "POST /posts/:post_id/repost" do
    context "未ログインの場合" do
      it "リポストできず、ログイン画面へ移動する" do
        post post_repost_path(other_user_post)
        expect(response).to redirect_to("/users/sign_in")

        sign_in_as(user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "他のユーザーのポストをリポストすると、件数が1件増える" do
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")

        post_repost_path = form["action"]
        post post_repost_path

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "自分のポストもリポストできる" do
        user_post = user.posts.create!(body: "自分のポスト")
        get root_path

        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/repost']")
        post_repost_path = form["action"]
        post post_repost_path

        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "フォロー中タブの2ページ目からリポストすると、同じタブとページに戻る" do
        user.outgoing_follows.create!(followed: other_user)
        35.times { user.posts.create!(body: "新しいポスト") }
        get root_path(page: 2, tab: "following")
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        post_repost_path = form["action"]
        post post_repost_path

        expect(response).to redirect_to("/?page=2&tab=following")
      end

      it "プロフィールからリポストすると、同じプロフィールに戻る" do
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        post_repost_path = form["action"]
        post post_repost_path

        expect(response).to redirect_to("/users/#{other_user.id}")
      end

      it "同じポストに2回リポストを送っても、件数は1件のままになる" do
        2.times do
          post post_repost_path(other_user_post)
          expect(response).to have_http_status(:see_other)
        end

        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "存在しないポストには404を返す" do
        post post_repost_path(Post.maximum(:id) + 1)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "DELETE /posts/:post_id/repost" do
    context "未ログインの場合" do
      it "リポストを取り消せず、ログイン画面へ移動する" do
        Repost.create!(post: other_user_post, user: user)

        delete post_repost_path(other_user_post)
        expect(response).to redirect_to("/users/sign_in")

        sign_in_as(user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")
      end
    end

    context "ログイン済みの場合" do
      before { sign_in_as(user) }

      it "リポストを取り消すと、件数が1件減る" do
        Repost.create!(post: other_user_post, user: user)
        get root_path
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("true")
        expect(form.at_css("button").text.strip).to eq("1")

        post_repost_path = form["action"]
        post post_repost_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("0")
      end

      it "フォロー中タブの2ページ目から取り消すと、同じタブとページに戻る" do
        user.outgoing_follows.create!(followed: other_user)
        35.times { user.posts.create!(body: "新しいポスト") }
        Repost.create!(post: other_user_post, user: user)
        get root_path(page: 2, tab: "following")
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        post_repost_path = form["action"]
        post post_repost_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/?page=2&tab=following")
      end

      it "プロフィールから取り消すと、同じプロフィールに戻る" do
        Repost.create!(post: other_user_post, user: user)
        get user_path(other_user)
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        post_repost_path = form["action"]
        post post_repost_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to redirect_to("/users/#{other_user.id}")
      end

      it "リポストしていないポストの取り消しを送っても、他のユーザーのリポストは残る" do
        Repost.create!(post: other_user_post, user: other_user)

        delete post_repost_path(other_user_post)

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        form = Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{other_user_post.id}/repost']")
        expect(form.at_css("button")["aria-pressed"]).to eq("false")
        expect(form.at_css("button").text.strip).to eq("1")
      end

      it "存在しないポストには404を返す" do
        delete post_repost_path(Post.maximum(:id) + 1)

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
