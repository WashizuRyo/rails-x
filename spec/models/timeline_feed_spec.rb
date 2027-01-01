require "rails_helper"

RSpec.describe TimelineFeed, type: :model do
  describe "#entries" do
    let(:author) { create_confirmed_user(email: "author@example.com") }
    let(:reposter) { create_confirmed_user(email: "reposter@example.com") }
    let(:other_reposter) { create_confirmed_user(email: "other-reposter@example.com") }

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

    it "日時がすべて同じでも、重複や抜けなくページを分ける" do
      same_time = 1.day.ago
      expected_rows = Array.new(20) do |index|
        target = author.posts.create!(body: "ポスト#{index}", created_at: same_time)
        reposters = [ author, reposter, other_reposter ]
        reposters.each { |user| Repost.create!(post: target, user: user, created_at: same_time) }
        [ nil, *reposters.map(&:id) ].map { |reposter_id| [ target.id, reposter_id ] }
      end.flatten(1)

      feed = TimelineFeed.new(posts: Post.all, reposts: Repost.all)
      paged_entries = [ 0, 35, 70 ].flat_map { |offset| feed.entries(limit: 35, offset: offset) }

      expect(paged_entries.map { |entry| [ entry.post.id, entry.reposter_id ] }).to match_array(expected_rows)
    end
  end
end
