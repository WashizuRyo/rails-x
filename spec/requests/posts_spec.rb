require "rails_helper"

RSpec.describe "ポスト", type: :request do
  let(:user) { User.create!(email: "author@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:page) { Nokogiri::HTML5(response.body) }

  context "未ログインの場合" do
    it "ログインとサインアップの案内を表示し、フォームやポストを表示しない" do
      user.posts.create!(body: "ログインすると読める投稿")

      get root_path

      expect(page.at_css("textarea")).to be_nil
      expect(page.at_css("section[aria-labelledby='timeline-heading']")).to be_nil
      expect(page.at_css(".post-body")).to be_nil
      expect(page.at_css("a[href='#{new_user_session_path}']").text).to eq("ログイン")
      expect(page.at_css("a[href='#{new_user_registration_path}']").text).to eq("サインアップ")
    end

    it "投稿するとログイン画面へ移動する" do
      expect {
        post "/posts", params: { post: { body: "未ログインの投稿" } }
      }.not_to change { user.posts.count }

      expect(response).to redirect_to(new_user_session_path)
    end

    it "削除してもポストが残り、ログイン画面へ移動する" do
      own_post = user.posts.create!(body: "未ログイン時に残る投稿")

      expect {
        delete "/posts/#{own_post.id}"
      }.not_to change { user.posts.count }

      expect(response).to redirect_to(new_user_session_path)
    end

    it "編集画面を開くとログイン画面へ移動する" do
      own_post = user.posts.create!(body: "元の本文")

      get "/posts/#{own_post.id}/edit"

      expect(response).to redirect_to(new_user_session_path)
    end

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

    it "全ユーザーのポストを日時とIDの降順で、投稿者の個別ページへのリンク付きで表示する" do
      same_time = 1.day.ago
      other_user.posts.create!(body: "同時刻の別ユーザーの投稿", created_at: same_time)
      user.posts.create!(body: "同時刻の自分の投稿", created_at: same_time)
      other_user.posts.create!(body: "最新の投稿")
      user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)

      get root_path

      timeline = page.at_css("section[aria-labelledby='timeline-heading']")
      expect(timeline).to be_present
      expect(page.at_css("form[action='#{posts_path}'] ~ section")).to eq(timeline)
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

    it "ポストが0件でもログイン表示の横に自分のページへのリンクを表示する" do
      get root_path

      link = page.at_css("p a[href='/users/#{user.id}']")
      expect(link&.text).to eq("自分のページ")
      expect(link.parent.text).to include(user.email)
    end

    describe "ホームのページ送り" do
      let(:pagination_selector) { "nav[aria-label='ポスト一覧のページ送り']" }

      it "全ユーザーのポストを日時とIDの降順で35件ずつ表示する" do
        same_time = 1.day.ago
        user.posts.create!(body: "最古のポスト", created_at: same_time)
        same_time_bodies = 33.times.map do |index|
          user.posts.create!(body: "同時刻のポスト#{index}", created_at: same_time).body
        end
        other_user.posts.create!(body: "同時刻の別ユーザーのポスト", created_at: same_time)
        user.posts.create!(body: "最新のポスト")

        get root_path

        expect(Nokogiri::HTML5(response.body).css(".post-body").map(&:text)).to eq(
          [ "最新のポスト", "同時刻の別ユーザーのポスト", *same_time_bodies.reverse ]
        )

        get root_path(page: 2)

        expect(page.css(".post-body").map(&:text)).to eq([ "最古のポスト" ])
      end

      it "0件と35件ではページ送りを表示しない" do
        get root_path(page: 99)

        empty_page = Nokogiri::HTML5(response.body)
        expect(empty_page.css(".post-body")).to be_empty
        expect(empty_page.at_css(pagination_selector)).to be_nil

        35.times { |index| user.posts.create!(body: "ポスト#{index}") }
        get root_path

        expect(page.css(".post-body").size).to eq(35)
        expect(page.at_css(pagination_selector)).to be_nil
      end

      it "空や無効なページ番号では先頭を、範囲を超える番号では末尾を表示する" do
        bodies = 36.times.map { |index| user.posts.create!(body: "ポスト#{index}").body }.reverse

        [ "", "abc", "1.5", "2abc", "0", "-2", [ "2" ], { number: "2" } ].each do |invalid_page|
          get root_path(page: invalid_page)

          expect(response).to have_http_status(:ok)
          expect(Nokogiri::HTML5(response.body).css(".post-body").map(&:text)).to eq(bodies.first(35))
        end

        get root_path(page: "9" * 100)

        expect(page.css(".post-body").map(&:text)).to eq(bodies.last(1))
      end

      it "先頭・末尾と現在ページの前後2ページを、前後のリンクと省略記号付きで表示する" do
        same_time = 1.day.ago
        bodies = 351.times.map do |index|
          other_user.posts.create!(body: "ポスト#{index}", created_at: same_time).body
        end

        bodies.reverse.each_slice(35).with_index(1) do |expected_bodies, number|
          get root_path(page: number)

          document = Nokogiri::HTML5(response.body)
          expect(document.css(".post-body").map(&:text)).to eq(expected_bodies)
          navigation = document.at_css("section[aria-labelledby='timeline-heading'] + #{pagination_selector}")
          expect(navigation.at_css("[aria-current='page']").text).to eq(number.to_s)
          links = navigation.css("a").to_h { |link| [ link.text, link["href"] ] }
          expect(links["前へ"]).to eq(root_path(page: number - 1)) if number > 1
          expect(links["次へ"]).to eq(root_path(page: number + 1)) if number < 11
          expect(links).not_to have_key("前へ") if number == 1
          expect(links).not_to have_key("次へ") if number == 11
        end

        get root_path(page: 6)

        navigation = page.at_css(pagination_selector)
        expect(navigation.text.split).to eq(%w[前へ 1 … 4 5 6 7 8 … 11 次へ])
        expect(navigation.css("a").to_h { |link| [ link.text, link["href"] ] }).to eq(
          { "前へ" => root_path(page: 5), "1" => root_path(page: 1), "4" => root_path(page: 4),
            "5" => root_path(page: 5), "7" => root_path(page: 7), "8" => root_path(page: 8),
            "11" => root_path(page: 11), "次へ" => root_path(page: 7) }
        )
      end
    end

    describe "ポストの作成" do
      context "2ページ目から投稿する場合" do
        let(:older_post) { other_user.posts.create!(body: "最古のポスト", created_at: 1.day.ago) }
        let(:form_page) { Nokogiri::HTML5(response.body).at_css("form[action='#{posts_path}'] input[name='page']") }

        before do
          older_post
          35.times { |index| other_user.posts.create!(body: "ポスト#{index}") }
          get root_path(page: 2)
        end

        it "保存するとホームの1ページ目に戻り、新しいポストを表示する" do
          expect(form_page&.[]("value")).to eq("2")

          post posts_path, params: { page: form_page["value"], post: { body: "新しいポスト" } }

          expect(response).to have_http_status(:see_other)
          expect(response).to redirect_to(root_path)

          follow_redirect!

          expect(page.at_css("[aria-current='page']").text).to eq("1")
          expect(page.css(".post-body").size).to eq(35)
          expect(page.at_css(".post-body").text).to eq("新しいポスト")
        end

        it "入力エラー時は本文とエラーを保持し、2ページ目を再表示する" do
          body = "あ" * 281
          expect(form_page&.[]("value")).to eq("2")

          expect {
            post posts_path, params: { page: form_page["value"], post: { body: body } }
          }.not_to change { user.posts.count }

          expect(response).to have_http_status(:unprocessable_content)
          expect(page.at_css("textarea").text).to eq(body)
          expect(page.at_css("#post-body-errors").text).to include("280文字以内")
          expect(page.css(".post-body").map(&:text)).to eq([ older_post.body ])
          expect(page.at_css("[aria-current='page']").text).to eq("2")
          expect(page.at_css("form[action='#{posts_path}'] input[name='page']")["value"]).to eq("2")
        end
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

      it "本文が281文字なら入力とエラーを保持し、保存済みのポストをホームと同じ順序で表示する" do
        body = "あ" * 281
        same_time = 1.day.ago
        user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
        user.posts.create!(body: "自分の投稿", created_at: same_time)
        other_user.posts.create!(body: "別ユーザーの投稿", created_at: same_time)

        get root_path
        home_bodies = Nokogiri::HTML5(response.body).css(".post-body").map(&:text)

        expect {
          post "/posts", params: { post: { body: body } }
        }.not_to change { user.posts.count }

        expect(response).to have_http_status(422)
        expect(page.at_css("textarea").text).to eq(body)
        expect(page.at_css("#post-body-errors").text).to include("280文字以内")
        expect(page.css(".post-body").map(&:text)).to eq(home_bodies)
      end
    end

    describe "ポストの編集" do
      let!(:own_post) { user.posts.create!(body: "元の本文", created_at: 1.year.ago) }

      it "自分のポストにだけ編集リンクを表示する" do
        newer_post = user.posts.create!(body: "新しい自分の投稿")
        other_user.posts.create!(body: "別ユーザーの投稿")

        get root_path

        articles = page.css("section[aria-labelledby='timeline-heading'] article")
        edit_links = articles.css("a[href$='/edit']")
        expect(edit_links.map(&:text)).to eq([ "編集", "編集" ])
        expect(edit_links.map { |link| link["href"] }).to eq([
          "/posts/#{newer_post.id}/edit", "/posts/#{own_post.id}/edit"
        ])
      end

      it "現在の本文と保存ボタンを表示し、キャンセルで保存済みの本文を表示する" do
        get "/posts/#{own_post.id}/edit"

        expect(response).to have_http_status(:ok)
        form = page.at_css("form[action='#{post_path(own_post)}']")
        expect(form.at_css('input[name="_method"]')["value"]).to eq("patch")
        expect(form.at_css("textarea").text).to eq(own_post.body)
        expect(form.at_css("textarea")["aria-invalid"]).to be_nil
        expect(form.at_css('input[type="submit"]')["value"]).to eq("保存")
        cancel = page.at_css("a[href='#{root_path}']")
        expect(cancel.text).to eq("キャンセル")

        get cancel["href"]

        expect(Nokogiri::HTML5(response.body).at_css(".post-body").text).to eq("元の本文")
      end

      it "過去のポストを280文字の本文で保存し、303でホームに戻って通知と本文を表示する" do
        body = "あ" * 280

        expect {
          patch post_path(own_post), params: { post: { body: body, user_id: other_user.id, created_at: Time.current } }
        }.not_to change { [ own_post.reload.user_id, own_post.created_at, Post.count ] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(root_path)
        expect(own_post.body).to eq(body)
        follow_redirect!
        expect(page.at_css('[role="status"]').text).to eq("投稿を編集しました")
        expect(page.at_css(".post-body").text).to eq(body)
      end

      it "同じポストを開いた複数のタブで、最後に保存した本文を反映する" do
        actions = Array.new(2) do
          get edit_post_path(own_post)
          form = Nokogiri::HTML5(response.body).at_css("form[action='#{post_path(own_post)}']")
          expect(form.at_css("textarea").text).to eq("元の本文")
          form["action"]
        end

        post actions.first, params: { _method: "patch", post: { body: "最初のタブでの変更" } }
        expect(response).to have_http_status(:see_other)
        expect(own_post.reload.body).to eq("最初のタブでの変更")

        post actions.last, params: { _method: "patch", post: { body: "元の本文" } }
        expect(response).to have_http_status(:see_other)
        expect(own_post.reload.body).to eq("元の本文")
        follow_redirect!
        expect(page.at_css(".post-body").text).to eq("元の本文")
        expect(page.at_css("article").text).to include("編集済み")
      end

      it "未編集のポストを同じ本文で保存しても編集済みと表示しない" do
        patch post_path(own_post), params: { post: { body: own_post.body } }

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        expect(page.at_css("article").text).not_to include("編集済み")
      end

      it "他のユーザーにも編集済みと表示し、投稿日時とIDによる表示順を維持する" do
        other_user.posts.create!(body: "同時刻でIDが大きい投稿", created_at: own_post.created_at)
        other_user.posts.create!(body: "最新の投稿")
        user.posts.create!(body: "より古い投稿", created_at: own_post.created_at - 1.day)
        get root_path
        original_order = Nokogiri::HTML5(response.body).css(".post-body").map(&:text)

        patch post_path(own_post), params: { post: { body: "編集後の本文" } }
        expect(response).to have_http_status(:see_other)
        delete destroy_user_session_path
        post user_session_path, params: { user: { email: other_user.email, password: "password123" } }
        get root_path

        expect(page.css(".post-body").map(&:text)).to eq(original_order.map { |body| body == "元の本文" ? "編集後の本文" : body })
        edited_articles = page.css("article").select { |article| article.text.include?("編集済み") }
        expect(edited_articles.map { |article| article.at_css(".post-body").text }).to eq([ "編集後の本文" ])
      end

      [
        [ "空欄", "", "本文を入力してください" ],
        [ "空白・改行のみ", " \n\t　", "本文を入力してください" ],
        [ "281文字", "あ" * 281, "280文字以内" ]
      ].each do |kind, body, error|
        it "本文が#{kind}の保存を拒否し、編集画面に入力とエラーを表示する" do
          expect {
            patch post_path(own_post), params: { post: { body: body } }
          }.not_to change { own_post.reload.body }

          expect(response).to have_http_status(422)
          form = page.at_css("form[action='#{post_path(own_post)}']")
          expect(form.at_css("textarea").text).to eq(body)
          expect(form.at_css("textarea")["aria-invalid"]).to eq("true")
          expect(form.at_css("#post-body-errors").text).to include(error)
        end
      end

      it "他人のポストの編集画面と保存には404を返し、本文を残す" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        get edit_post_path(other_post)
        expect(response).to have_http_status(:not_found)

        expect {
          patch post_path(other_post), params: { post: { body: "変更後の本文" } }
        }.not_to change { other_post.reload.body }
        expect(response).to have_http_status(:not_found)
      end

      it "編集画面を開いた後に削除されたポストの編集画面と保存には404を返す" do
        get edit_post_path(own_post)
        expect(response).to have_http_status(:ok)
        delete post_path(own_post)

        get edit_post_path(own_post)
        expect(response).to have_http_status(:not_found)
        patch post_path(own_post), params: { post: { body: "変更後の本文" } }
        expect(response).to have_http_status(:not_found)
        expect(Post.exists?(own_post.id)).to be(false)
      end

      it "存在しないポストの編集画面と保存には404を返す" do
        get edit_post_path(0)
        expect(response).to have_http_status(:not_found)
        patch post_path(0), params: { post: { body: "変更後の本文" } }
        expect(response).to have_http_status(:not_found)
      end
    end

    describe "ポストの削除" do
      let!(:own_post) { user.posts.create!(body: "削除する投稿") }

      it "自分のポストすべてにだけ確認付きの削除フォームを表示する" do
        older_post = user.posts.create!(body: "以前の投稿", created_at: 1.day.ago)
        other_user.posts.create!(body: "別ユーザーの投稿")

        get root_path

        forms = page.css('section[aria-labelledby="timeline-heading"] form')
        expect(forms.map { |form| form["action"] }).to eq([ post_path(own_post), post_path(older_post) ])
        forms.each do |form|
          expect(form["method"]).to eq("post")
          expect(form.at_css('input[name="_method"]')["value"]).to eq("delete")
          expect(form["data-turbo-confirm"]).to eq("このポストを削除しますか？")
          expect(form.at_css('button[type="submit"]').text).to eq("削除")
        end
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
        expect(page.css(".post-body").map(&:text)).to eq([ "次に新しい投稿", "以前の投稿" ])

        get root_path
        expect(Nokogiri::HTML5(response.body).css(".post-body").map(&:text)).to eq([ "次に新しい投稿", "以前の投稿" ])
      end

      it "最後の自分のポストを削除しても、他のユーザーのポストを表示する" do
        other_post = other_user.posts.create!(body: "別ユーザーの投稿")

        delete "/posts/#{own_post.id}"

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        expect(page.css(".post-body").map(&:text)).to eq([ other_post.body ])
        expect(user.posts.reload).to be_empty
        expect(Post.exists?(other_post.id)).to be(true)
      end

      it "最後のポストを削除すると、一覧が消えて投稿フォームが表示される" do
        delete post_path(own_post)

        expect(response).to have_http_status(:see_other)
        follow_redirect!
        expect(page.at_css("section[aria-labelledby='timeline-heading']")).to be_nil
        expect(page.at_css("form[action='#{posts_path}'] textarea")).to be_present
      end

      it "画面表示後に新しいポストが作成されても、表示時のIDのポストだけを削除する" do
        get root_path
        action = page.at_css('section[aria-labelledby="timeline-heading"] form')["action"]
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
