require "rails_helper"

RSpec.describe Like, type: :model do
  describe "外部キー制約" do
    let(:author) { User.create!(email: "author@example.com", password: "password123") }
    let(:liker) { User.create!(email: "liker@example.com", password: "password123") }
    let(:post_record) { author.posts.create!(body: "いいねするポスト") }

    it "ポストを削除すると、そのポストのいいねも削除される" do
      like = described_class.create!(post: post_record, user: liker)

      post_record.delete

      expect(described_class.exists?(like.id)).to be(false)
    end

    it "ユーザーを削除すると、そのユーザーが付けたいいねだけが削除される" do
      like = described_class.create!(post: post_record, user: liker)
      author_like = described_class.create!(post: post_record, user: author)

      liker.delete

      expect(described_class.exists?(like.id)).to be(false)
      expect(described_class.exists?(author_like.id)).to be(true)
    end
  end

  describe ".summaries_for" do
    let(:user) { User.create!(email: "user@example.com", password: "password123") }
    let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

    it "ポストごとの合計件数と、指定ユーザーがいいねしたかを返す" do
      liked_post = other_user.posts.create!(body: "両方のユーザーがいいねしたポスト")
      other_liked_post = other_user.posts.create!(body: "他のユーザーだけがいいねしたポスト")
      described_class.create!(post: liked_post, user: user)
      described_class.create!(post: liked_post, user: other_user)
      described_class.create!(post: other_liked_post, user: other_user)

      expect(described_class.summaries_for(other_user.posts, user: user)).to eq(
        liked_post.id => [ 2, true ],
        other_liked_post.id => [ 1, false ]
      )
    end

    it "集計対象外のポストといいねが0件のポストを結果から省く" do
      liked_post = other_user.posts.create!(body: "いいねがある集計対象のポスト")
      unliked_post = other_user.posts.create!(body: "いいねが0件のポスト")
      excluded_post = other_user.posts.create!(body: "集計対象外のポスト")
      described_class.create!(post: liked_post, user: user)
      described_class.create!(post: excluded_post, user: user)

      expect(described_class.summaries_for([ liked_post, unliked_post ], user: user)).to eq(
        liked_post.id => [ 1, true ]
      )
    end

    it "集計対象が空なら空のハッシュを返す" do
      liked_post = other_user.posts.create!(body: "いいねがあるポスト")
      described_class.create!(post: liked_post, user: user)

      expect(described_class.summaries_for([], user: user)).to eq({})
    end
  end
end
