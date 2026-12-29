require "rails_helper"

RSpec.describe "ポスト", type: :request do
  let(:user) { User.create!(email: "author@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  describe "POST /posts" do
    context "未ログインの場合" do
      it "投稿するとログイン画面へ移動する" do
        expect {
          post posts_path, params: { post: { body: "未ログインの投稿" } }
        }.not_to change { user.posts.count }

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "ログイン済みの場合" do
      before do
        post user_session_path, params: { user: { email: user.email, password: "password123" } }
      end

      it "投稿を保存し、成功メッセージを表示する" do
        body = "  日本語😀 https://example.com\n<script>alert(1)</script>  \n"

        expect {
          post posts_path, params: { post: { body: body } }
        }.to change { user.posts.count }.by(1)

        expect(user.posts.last.body).to eq("  日本語😀 https://example.com\n<script>alert(1)</script>  \n")
        expect(response).to redirect_to(root_path)

        follow_redirect!
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css('[role="status"]').text).to eq("ポストしました。")
        expect(page.at_css("textarea").text).to eq("")
        expect(page.at_css(".post-body").text).to eq(body)
        expect(page.at_css(".post-body script")).to be_nil
      end

      it "本文が281文字なら入力とエラーを保持し、保存済みのポストを日時とIDの降順で表示する" do
        body = "あ" * 281
        user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
        user.posts.create!(body: "自分の投稿", created_at: 1.day.ago)
        other_user.posts.create!(body: "別ユーザーの投稿", created_at: 1.day.ago)

        expect {
          post posts_path, params: { post: { body: body } }
        }.not_to change { user.posts.count }

        expect(response).to have_http_status(422)
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("textarea").text).to eq("あ" * 281)
        expect(page.at_css("#post-body-errors").text).to include("280文字以内")
        expect(page.css(".post-body").map(&:text)).to eq([
          "別ユーザーの投稿", "自分の投稿", "以前の投稿"
        ])
      end

      it "2ページ目から保存するとホームの1ページ目に戻り、新しいポストを表示する" do
        other_user.posts.create!(body: "最古のポスト", created_at: 1.day.ago)
        35.times { |index| other_user.posts.create!(body: "ポスト#{index}") }
        get root_path(page: 2)

        posts_path = Nokogiri::HTML5(response.body).at_css("form:has(textarea)")["action"]
        expect(posts_path).to eq(posts_path(page: 2))

        post posts_path, params: { post: { body: "新しいポスト" } }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(root_path)

        follow_redirect!

        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("nav[aria-label='ポスト一覧のページネーション'] [aria-current='page']").text).to eq("1")
        expect(page.css(".post-body").size).to eq(35)
        expect(page.at_css(".post-body").text).to eq("新しいポスト")
      end

      it "2ページ目からの投稿で入力エラーが出ると、本文とエラーを保持して2ページ目を再表示する" do
        older_post = other_user.posts.create!(body: "最古のポスト", created_at: 1.day.ago)
        35.times { |index| other_user.posts.create!(body: "ポスト#{index}") }
        get root_path(page: 2)

        body = "あ" * 281
        posts_path = Nokogiri::HTML5(response.body).at_css("form:has(textarea)")["action"]
        expect {
          post posts_path, params: { post: { body: body } }
        }.not_to change { user.posts.count }

        expect(response).to have_http_status(:unprocessable_content)
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("textarea").text).to eq(body)
        expect(page.at_css("#post-body-errors").text).to include("280文字以内")
        expect(page.css(".post-body").map(&:text)).to eq([ older_post.body ])
        expect(page.at_css("nav[aria-label='ポスト一覧のページネーション'] [aria-current='page']").text).to eq("2")
        expect(page.at_css("form:has(textarea)")["action"]).to eq(posts_path(page: 2))
      end
    end
  end

  describe "GET /posts/:id/edit" do
    context "未ログインの場合" do
      it "編集画面を開くとログイン画面へ移動する" do
        own_post = user.posts.create!(body: "元の本文")

        get edit_post_path(own_post)

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "ログイン済みの場合" do
      before do
        post user_session_path, params: { user: { email: user.email, password: "password123" } }
      end

      let!(:own_post) { user.posts.create!(body: "元の本文", created_at: 1.year.ago) }

      it "現在の本文と保存ボタンを表示する" do
        get edit_post_path(own_post)

        expect(response).to have_http_status(:ok)
        page = Nokogiri::HTML5(response.body)
        form = page.at_css("form[action='#{post_path(own_post)}']")
        expect(form.at_css('input[name="_method"]')["value"]).to eq("patch")
        expect(form.at_css("textarea").text).to eq(own_post.body)
        expect(form.at_css("textarea")["aria-invalid"]).to be_nil
        expect(form.at_css('input[type="submit"]')["value"]).to eq("保存")
      end

      it "キャンセルすると保存済みの本文を表示する" do
        get edit_post_path(own_post)

        page = Nokogiri::HTML5(response.body)
        cancel = page.at_css("main a[href='#{root_path}']")
        expect(cancel.text).to eq("キャンセル")

        root_path = cancel["href"]
        get root_path

        expect(Nokogiri::HTML5(response.body).at_css(".post-body").text).to eq("元の本文")
      end

      it "外部サイトのURLを戻り先に指定しても、キャンセルのリンク先はホームになる" do
        get edit_post_path(own_post, return_to: "https://example.com/")

        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("main a[href='#{root_path}']")&.text).to eq("キャンセル")
      end

      it "javascript:で始まるURLを戻り先に指定しても、キャンセルのリンク先はホームになる" do
        get edit_post_path(own_post, return_to: "javascript://#{host}/%0Aalert(1)")

        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("main a[href='#{root_path}']")&.text).to eq("キャンセル")
      end

      it "他人のポストの編集画面には404を返す" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        get edit_post_path(other_post)

        expect(response).to have_http_status(:not_found)
      end

      it "存在しないポストの編集画面には404を返す" do
        get edit_post_path(0)

        expect(response).to have_http_status(:not_found)
      end

      it "プロフィールから開いた編集をキャンセルすると元のページに戻り、変更前の本文を表示する" do
        get user_path(user)

        edit_link = Nokogiri::HTML5(response.body).css("article a").find { |link| link.text == "編集" }
        expect(edit_link).to be_present
        edit_post_path = edit_link["href"]
        get edit_post_path

        edit_page = Nokogiri::HTML5(response.body)
        cancel_link = edit_page.css("a").find { |link| link.text == "キャンセル" }
        user_path = cancel_link["href"]
        expect(user_path).to eq(user_path(user))
        get user_path

        expect(Nokogiri::HTML5(response.body).at_css(".post-body").text).to eq("元の本文")
      end
    end
  end

  describe "PATCH /posts/:id" do
    context "未ログインの場合" do
      it "編集を保存しても本文は変わらずログイン画面へ移動する" do
        own_post = user.posts.create!(body: "元の本文")

        expect {
          patch post_path(own_post), params: { post: { body: "変更後の本文" } }
        }.not_to change { own_post.reload.body }

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "ログイン済みの場合" do
      before do
        post user_session_path, params: { user: { email: user.email, password: "password123" } }
      end

      let!(:own_post) { user.posts.create!(body: "元の本文", created_at: 1.year.ago) }

      it "編集を保存し、ホームに戻る" do
        body = "あ" * 280

        expect {
          patch post_path(own_post), params: { post: { body: body, user_id: other_user.id, created_at: Time.current } }
        }.not_to change { [ own_post.reload.user_id, own_post.created_at, Post.count ] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(root_path)
        expect(own_post.body).to eq(body)
        follow_redirect!
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css('[role="status"]').text).to eq("投稿を編集しました")
        expect(page.at_css(".post-body").text).to eq("あ" * 280)
      end

      it "未編集のポストを同じ本文で保存しても編集済みと表示しない" do
        patch post_path(own_post), params: { post: { body: own_post.body } }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("article").text).not_to include("編集済み")
      end

      it "編集されたポストを他のユーザーにも編集済みと表示する" do
        other_user.posts.create!(body: "未編集のポスト")

        patch post_path(own_post), params: { post: { body: "編集後の本文" } }
        expect(response).to have_http_status(:see_other)
        delete destroy_user_session_path
        post user_session_path, params: { user: { email: other_user.email, password: "password123" } }
        get root_path

        page = Nokogiri::HTML5(response.body)
        edited_articles = page.css("article").select { |article| article.text.include?("編集済み") }
        expect(edited_articles.map { |article| article.at_css(".post-body").text }).to eq([ "編集後の本文" ])
      end

      it "編集しても投稿日時とIDによる表示順を維持する" do
        other_user.posts.create!(body: "同時刻でIDが大きい投稿", created_at: own_post.created_at)
        other_user.posts.create!(body: "最新の投稿")
        user.posts.create!(body: "より古い投稿", created_at: own_post.created_at - 1.day)

        patch post_path(own_post), params: { post: { body: "編集後の本文" } }
        expect(response).to have_http_status(:see_other)
        delete destroy_user_session_path
        post user_session_path, params: { user: { email: other_user.email, password: "password123" } }
        get root_path

        page = Nokogiri::HTML5(response.body)
        expect(page.css(".post-body").map(&:text)).to eq([
          "最新の投稿", "同時刻でIDが大きい投稿", "編集後の本文", "より古い投稿"
        ])
      end

      it "本文が空欄の保存を拒否し、編集画面に入力とエラーを表示する" do
        body = ""

        expect {
          patch post_path(own_post), params: { post: { body: body } }
        }.not_to change { own_post.reload.body }

        expect(response).to have_http_status(422)
        page = Nokogiri::HTML5(response.body)
        form = page.at_css("form[action='#{post_path(own_post)}']")
        expect(form.at_css("textarea").text).to eq(body)
        expect(form.at_css("textarea")["aria-invalid"]).to eq("true")
        expect(form.at_css("#post-body-errors").text).to include("本文を入力してください")
      end

      it "他人のポストの編集を保存しようとすると404を返す" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        expect {
          patch post_path(other_post), params: { post: { body: "変更後の本文" } }
        }.not_to change { other_post.reload.body }
        expect(response).to have_http_status(:not_found)
      end

      it "存在しないポストの保存には404を返す" do
        patch post_path(0), params: { post: { body: "変更後の本文" } }

        expect(response).to have_http_status(:not_found)
      end

      it "プロフィールからの編集時に入力エラーが出ても、修正して保存すると元のページに戻る" do
        get user_path(user)

        edit_link = Nokogiri::HTML5(response.body).css("article a").find { |link| link.text == "編集" }
        expect(edit_link).to be_present
        edit_post_path = edit_link["href"]
        get edit_post_path

        form = Nokogiri::HTML5(response.body).at_css("main form")
        post_path = form["action"]
        post post_path, params: { _method: "patch", post: { body: "" } }

        expect(response).to have_http_status(422)
        error_page = Nokogiri::HTML5(response.body)
        expect(error_page.at_css("#post-body-errors").text).to include("本文を入力してください")
        expect(error_page.at_css("main a[href='#{user_path(user)}']").text).to eq("キャンセル")
        post_path = error_page.at_css("main form")["action"]
        post post_path, params: { _method: "patch", post: { body: "変更後の本文" } }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(user_path(user))
        follow_redirect!
        expect(Nokogiri::HTML5(response.body).at_css(".post-body").text).to eq("変更後の本文")
      end
    end
  end

  describe "DELETE /posts/:id" do
    context "未ログインの場合" do
      it "削除してもポストが残り、ログイン画面へ移動する" do
        own_post = user.posts.create!(body: "未ログイン時に残る投稿")

        expect {
          delete post_path(own_post)
        }.not_to change { user.posts.count }

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "ログイン済みの場合" do
      before do
        post user_session_path, params: { user: { email: user.email, password: "password123" } }
      end

      let!(:own_post) { user.posts.create!(body: "削除する投稿") }

      it "自分のポストは削除できる" do
        user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
        user.posts.create!(body: "次に新しい投稿", created_at: 1.day.ago)

        expect {
          delete post_path(own_post)
        }.to change { user.posts.count }.by(-1)

        expect(Post).not_to exist(own_post.id)
        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(root_path)
        follow_redirect!
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css('[role="status"]').text).to eq("ポストを削除しました。")
        expect(page.css(".post-body").map(&:text)).to eq([ "次に新しい投稿", "以前の投稿" ])
      end

      it "最後のポストを削除すると、一覧が消えて投稿フォームが表示される" do
        delete post_path(own_post)

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        page = Nokogiri::HTML5(response.body)
        expect(page.at_css("main > section")).to be_nil
        expect(page.at_css("form[action='#{posts_path(page: 1)}'] textarea")).to be_present
      end

      it "他人のポストを削除せず、404を返す" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        expect {
          delete post_path(other_post)
        }.not_to change(Post, :count)

        expect(response).to have_http_status(:not_found)
      end

      it "存在しないIDには404を返し、既存のポストを残す" do
        expect {
          delete post_path(0)
        }.not_to change(Post, :count)

        expect(response).to have_http_status(:not_found)
      end

      it "削除済みのIDには404を返し、他のポストを残す" do
        remaining_post = user.posts.create!(body: "残す投稿")
        delete post_path(own_post)
        expect(response).to have_http_status(:see_other)

        delete post_path(own_post)

        expect(response).to have_http_status(:not_found)
        expect(Post).to exist(remaining_post.id)
      end

      it "プロフィールから最後のポストを削除すると、同じページに0件のメッセージを表示する" do
        get user_path(user)

        other_user.posts.create!(body: "他のユーザーのポスト")
        form = Nokogiri::HTML5(response.body).at_css("article .post-actions form")
        expect(form).to be_present
        expect(form["data-turbo-confirm"]).to eq("このポストを削除しますか？")
        expect(form.at_css("button").text).to eq("削除")

        post_path = form["action"]
        post post_path, params: { _method: form.at_css("input[name='_method']")["value"] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(user_path(user))
        follow_redirect!
        updated_page = Nokogiri::HTML5(response.body)
        expect(updated_page.text).to include("まだ投稿がありません")
        expect(updated_page.css(".post-body")).to be_empty
      end
    end
  end
end
