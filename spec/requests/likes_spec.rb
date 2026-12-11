require "rails_helper"

RSpec.describe "/posts/:post_id/like", type: :request do
  let(:user) { User.create!(email: "user@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }
  let(:post_record) { other_user.posts.create!(body: "いいねするポスト") }

  def sign_in_as(account)
    post user_session_path, params: { user: { email: account.email, password: "password123" } }
  end

  def like_form
    Nokogiri::HTML5(response.body).at_css("form[action^='/posts/#{post_record.id}/like']")
  end

  it "ホームのポストカードからいいねでき、ハートの状態と0件から1件への変化を表示する" do
    post_record
    sign_in_as(user)
    get root_path

    expect(like_form).to be_present
    expect(like_form.at_css("button")["aria-pressed"]).to eq("false")
    expect(like_form.at_css("button").text).to include("0")

    post_like_path = like_form["action"]
    post post_like_path
    expect(response).to have_http_status(:see_other)
    follow_redirect!

    expect(like_form.at_css("button")["aria-pressed"]).to eq("true")
    expect(like_form.at_css("button").text).to include("1")
  end

  it "自分のポストへのいいねを個別ページで付け外しでき、他のユーザーのいいねは残る" do
    sign_in_as(user)
    post "/posts/#{post_record.id}/like"
    delete destroy_user_session_path
    sign_in_as(other_user)
    profile_path = user_path(other_user)
    get profile_path

    expect(like_form.at_css("button")["aria-pressed"]).to eq("false")
    expect(like_form.at_css("button").text).to include("1")

    post_like_path = like_form["action"]
    post post_like_path
    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(profile_path)
    follow_redirect!
    expect(like_form.at_css("button")["aria-pressed"]).to eq("true")
    expect(like_form.at_css("button").text).to include("2")

    post_like_path = like_form["action"]
    post post_like_path, params: { _method: like_form.at_css("input[name='_method']")["value"] }
    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(profile_path)
    follow_redirect!
    expect(like_form.at_css("button")["aria-pressed"]).to eq("false")
    expect(like_form.at_css("button").text).to include("1")
  end

  it "フォロー中の2ページ目でいいねを付け外ししても同じタブとページに戻る" do
    post_record
    sign_in_as(user)
    post user_follow_path(other_user)
    35.times { user.posts.create!(body: "新しいポスト") }
    timeline_path = root_path(tab: "following", page: 2)
    get timeline_path

    post_like_path = like_form["action"]
    post post_like_path
    expect(response).to redirect_to(timeline_path)
    follow_redirect!
    expect(like_form.at_css("button")["aria-pressed"]).to eq("true")

    post_like_path = like_form["action"]
    post post_like_path, params: { _method: like_form.at_css("input[name='_method']")["value"] }
    expect(response).to redirect_to(timeline_path)
    follow_redirect!
    expect(like_form.at_css("button")["aria-pressed"]).to eq("false")
  end

  it "未ログインではいいねの追加も解除もできない" do
    post "/posts/#{post_record.id}/like"
    expect(response).to redirect_to(new_user_session_path)

    delete "/posts/#{post_record.id}/like"
    expect(response).to redirect_to(new_user_session_path)

    sign_in_as(user)
    get root_path
    expect(like_form.at_css("button").text.strip).to eq("♡ 0")
  end

  it "追加と解除の再送で件数が重複せず、解除後に再びいいねできる" do
    sign_in_as(user)
    2.times do
      post "/posts/#{post_record.id}/like"
      expect(response).to have_http_status(:see_other)
    end
    follow_redirect!
    expect(like_form.at_css("button").text.strip).to eq("♥ 1")

    2.times do
      delete "/posts/#{post_record.id}/like"
      expect(response).to have_http_status(:see_other)
    end
    follow_redirect!
    expect(like_form.at_css("button").text.strip).to eq("♡ 0")

    post "/posts/#{post_record.id}/like"
    follow_redirect!
    expect(like_form.at_css("button").text.strip).to eq("♥ 1")
  end

  it "投稿の入力エラーでホームを再表示しても、いいね状態と件数が残る" do
    sign_in_as(user)
    post "/posts/#{post_record.id}/like"

    post posts_path, params: { post: { body: "" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(like_form.at_css("button")["aria-pressed"]).to eq("true")
    expect(like_form.at_css("button").text.strip).to eq("♥ 1")
  end

  it "いいねしたユーザーが退会すると、残ったポストの件数に反映される" do
    sign_in_as(user)
    post "/posts/#{post_record.id}/like"
    delete user_registration_path
    expect(response).to redirect_to(root_path)

    sign_in_as(other_user)
    get root_path
    expect(like_form.at_css("button").text.strip).to eq("♡ 0")
  end

  it "いいねのあるポストも削除でき、削除済みポストへの操作は404になる" do
    sign_in_as(user)
    post "/posts/#{post_record.id}/like"
    delete destroy_user_session_path
    sign_in_as(other_user)

    delete post_path(post_record)
    expect(response).to have_http_status(:see_other)
    follow_redirect!
    expect(like_form).to be_nil

    post "/posts/#{post_record.id}/like"
    expect(response).to have_http_status(:not_found)

    delete "/posts/#{post_record.id}/like"
    expect(response).to have_http_status(:not_found)
  end
end
