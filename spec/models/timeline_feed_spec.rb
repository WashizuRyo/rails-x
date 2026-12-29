require "rails_helper"

RSpec.describe TimelineFeed, type: :model do
  describe "#entries" do
    let(:author) { User.create!(email: "author@example.com", password: "password123") }
    let(:reposter) { User.create!(email: "reposter@example.com", password: "password123") }

    it "ポストとリポストを渡すと、日時の新しい順に返す" do
      old_post = author.posts.create!(body: "古いポスト", created_at: 4.hours.ago)
      new_post = author.posts.create!(body: "新しいポスト", created_at: 2.hours.ago)
      Repost.create!(post: new_post, user: reposter, created_at: 1.hour.ago)
      Repost.create!(post: old_post, user: reposter, created_at: 3.hours.ago)

      feed = TimelineFeed.new(posts: Post.all, reposts: Repost.all)

      expect(feed.entries.map { |entry| [ entry.post, entry.reposter_id ] }).to eq([
        [ new_post, reposter.id ],
        [ new_post, nil ],
        [ old_post, reposter.id ],
        [ old_post, nil ]
      ])
    end
  end
end
