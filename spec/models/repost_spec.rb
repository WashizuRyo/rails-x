require "rails_helper"

RSpec.describe Repost, type: :model do
  describe "外部キー制約" do
    let(:author) { create_confirmed_user(email: "author@example.com") }
    let(:reposter) { create_confirmed_user(email: "reposter@example.com") }
    let(:post_record) { author.posts.create!(body: "リポストするポスト") }

    it "ポストを削除すると、そのポストのリポストも削除される" do
      repost = Repost.create!(post: post_record, user: reposter)

      post_record.delete

      expect(Repost).not_to exist(repost.id)
    end

    it "ユーザーを削除すると、そのユーザーのリポストだけが削除される" do
      repost = Repost.create!(post: post_record, user: reposter)
      author_repost = Repost.create!(post: post_record, user: author)

      reposter.delete

      expect(Repost).not_to exist(repost.id)
      expect(Repost).to exist(author_repost.id)
    end
  end

  describe ".summaries_for" do
    let(:user) { create_confirmed_user(email: "user@example.com") }
    let(:other_user) { create_confirmed_user(email: "other@example.com") }

    it "ポストごとの合計件数と、指定ユーザーがリポストしたかを返す" do
      reposted_post = other_user.posts.create!(body: "両方のユーザーがリポストしたポスト")
      other_reposted_post = other_user.posts.create!(body: "他のユーザーだけがリポストしたポスト")
      Repost.create!(post: reposted_post, user: user)
      Repost.create!(post: reposted_post, user: other_user)
      Repost.create!(post: other_reposted_post, user: other_user)

      expect(Repost.summaries_for(other_user.posts, user: user)).to eq(
        reposted_post.id => [ 2, true ],
        other_reposted_post.id => [ 1, false ]
      )
    end

    it "集計対象外のポストとリポストが0件のポストを結果から省く" do
      reposted_post = other_user.posts.create!(body: "リポストがある集計対象のポスト")
      unreposted_post = other_user.posts.create!(body: "リポストが0件のポスト")
      excluded_post = other_user.posts.create!(body: "集計対象外のポスト")
      Repost.create!(post: reposted_post, user: user)
      Repost.create!(post: excluded_post, user: user)

      expect(Repost.summaries_for([ reposted_post, unreposted_post ], user: user)).to eq(
        reposted_post.id => [ 1, true ]
      )
    end

    it "集計対象が空なら空のハッシュを返す" do
      reposted_post = other_user.posts.create!(body: "リポストがあるポスト")
      Repost.create!(post: reposted_post, user: user)

      expect(Repost.summaries_for([], user: user)).to eq({})
    end
  end
end
