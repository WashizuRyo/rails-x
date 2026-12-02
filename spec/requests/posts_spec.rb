require "rails_helper"

RSpec.describe "Posts", type: :request do
  let(:user) { User.create!(email: "author@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:page) { Nokogiri::HTML5(response.body) }

  it "hides the form and redirects unauthenticated submissions to sign-in" do
    get root_path
    expect(page.at_css("textarea")).to be_nil

    expect {
      post "/posts", params: { post: { body: "未ログインの投稿" } }
    }.not_to change { user.posts.count }

    expect(response).to redirect_to(new_user_session_path)
  end

  context "when signed in" do
    before do
      post user_session_path, params: { user: { email: user.email, password: "password123" } }
    end

    it "offers a post form on the home page" do
      get root_path

      form = page.at_css('form[action="/posts"][method="post"]')
      expect(form.at_css('textarea[name="post[body]"]').text).to eq("")
      expect(form.text).to include("最大280文字")
      expect(form.at_css("input[type=submit]")["value"]).to eq("ポストする")
    end

    it "saves for the signed-in user, shows the original text, and clears the form" do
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

    it "shows only the current user's latest saved post" do
      user.posts.create!(body: "以前の投稿", created_at: 2.days.ago)
      user.posts.create!(body: "自分の最新投稿", created_at: 1.day.ago)
      other_user.posts.create!(body: "別ユーザーの投稿")

      get root_path

      expect(page.css(".post-body").map(&:text)).to eq([ "自分の最新投稿" ])
    end

    { empty: "", "whitespace-only": " \n\t　" }.each do |kind, body|
      it "rejects a #{kind} body and explains the error beside the field" do
        expect {
          post "/posts", params: { post: { body: body } }
        }.not_to change { user.posts.count }

        expect(response).to have_http_status(422)
        textarea = page.at_css("textarea")
        expect(textarea.text).to eq(body)
        expect(page.at_css("##{textarea['aria-describedby'].split.last}").text).to include("本文を入力してください")
      end
    end

    it "accepts 280 Unicode code points and retains a rejected 281-code-point body" do
      suffix = "😀👩‍💻 https://example.com"
      limit = "あ" * (280 - suffix.length) + suffix
      expect {
        post "/posts", params: { post: { body: limit } }
      }.to change { user.posts.count }.by(1)
      expect(user.posts.last.body).to eq(limit)

      too_long = limit + "😀"
      expect {
        post "/posts", params: { post: { body: too_long } }
      }.not_to change { user.posts.count }

      expect(response).to have_http_status(422)
      textarea = page.at_css("textarea")
      expect(textarea.text).to eq(too_long)
      expect(page.at_css("##{textarea['aria-describedby'].split.last}").text).to include("280文字以内")
      expect(page.at_css(".post-body").text).to eq(limit)
    end
  end
end
