require "rails_helper"

RSpec.describe HomeTimeline, type: :model do
  let(:current_user) { User.create!(email: "current-user@example.com", password: "password123") }
  let(:followed_user) { User.create!(email: "followed@example.com", password: "password123") }
  let(:not_followed_user) { User.create!(email: "not-followed@example.com", password: "password123") }

  describe ".normalize_tab" do
    it "フォロー中タブの指定だけを採用する" do
      expect(HomeTimeline.normalize_tab("following")).to eq("following")
      expect(HomeTimeline.normalize_tab(nil)).to be_nil
      expect(HomeTimeline.normalize_tab("unknown")).to be_nil
      expect(HomeTimeline.normalize_tab([ "following" ])).to be_nil
    end
  end

  describe "#initialize" do
    context "タブによる表示対象" do
      let(:same_time) { 1.day.ago }
      let!(:followed_user_post) { followed_user.posts.create!(body: "フォロー先のポスト", created_at: same_time) }
      let!(:current_user_post) { current_user.posts.create!(body: "自分のポスト", created_at: same_time) }
      let!(:old_followed_user_post) { followed_user.posts.create!(body: "古いポスト", created_at: 2.days.ago) }
      let!(:not_followed_user_post) { not_followed_user.posts.create!(body: "フォローしていないユーザーのポスト") }

      before { current_user.outgoing_follows.create!(followed: followed_user) }

      it "タブの指定がなければ全ユーザーのポストを日時とIDの降順で返す" do
        timeline = HomeTimeline.new(viewer: current_user, tab: nil, page: nil)

        expect(timeline.tab).to be_nil
        expect(timeline.entries.map(&:post)).to eq([ not_followed_user_post, current_user_post, followed_user_post, old_followed_user_post ])
      end

      it "フォロー中タブでは自分とフォロー先のポストだけを日時とIDの降順で返す" do
        timeline = HomeTimeline.new(viewer: current_user, tab: "following", page: nil)

        expect(timeline.tab).to eq("following")
        expect(timeline.entries.map(&:post)).to eq([ current_user_post, followed_user_post, old_followed_user_post ])
      end

      it "不正なタブの指定では全ユーザーのポストを返す" do
        timeline = HomeTimeline.new(viewer: current_user, tab: "unknown", page: nil)

        expect(timeline.tab).to be_nil
        expect(timeline.entries.map(&:post)).to eq([ not_followed_user_post, current_user_post, followed_user_post, old_followed_user_post ])
      end
    end

    context "フォロー中タブのリポスト" do
      let(:other_followed_user) { User.create!(email: "other-followed@example.com", password: "password123") }

      before do
        current_user.outgoing_follows.create!(followed: followed_user)
        current_user.outgoing_follows.create!(followed: other_followed_user)
      end

      it "投稿と複数のリポストを、それぞれ別の行として日時の降順で返す" do
        morning = followed_user.posts.create!(body: "おはよう", created_at: 4.hours.ago)
        followed_user.posts.create!(body: "昼ごはん", created_at: 3.hours.ago)
        Repost.create!(post: morning, user: current_user, created_at: 2.hours.ago)
        Repost.create!(post: morning, user: other_followed_user, created_at: 1.hour.ago)

        timeline = HomeTimeline.new(viewer: current_user, tab: "following", page: nil)

        expect(timeline.entries.map { |entry| [ entry.post.body, entry.reposter_id ] }).to eq([
          [ "おはよう", other_followed_user.id ],
          [ "おはよう", current_user.id ],
          [ "昼ごはん", nil ],
          [ "おはよう", nil ]
        ])
      end

      it "フォローしていないユーザーのポストも、フォロー先がリポストしていれば返す" do
        not_followed_post = not_followed_user.posts.create!(body: "広まったポスト")
        Repost.create!(post: not_followed_post, user: followed_user)

        timeline = HomeTimeline.new(viewer: current_user, tab: "following", page: nil)

        expect(timeline.entries.map { |entry| [ entry.post.body, entry.reposter_id ] }).to eq([ [ "広まったポスト", followed_user.id ] ])
      end

      it "自分のリポストを含め、フォローしていないユーザーのリポストは含めない" do
        followed_post = followed_user.posts.create!(body: "フォロー先のポスト", created_at: 1.day.ago)
        not_followed_post = not_followed_user.posts.create!(body: "対象外のポスト")
        Repost.create!(post: followed_post, user: not_followed_user)
        Repost.create!(post: not_followed_post, user: current_user)

        timeline = HomeTimeline.new(viewer: current_user, tab: "following", page: nil)

        expect(timeline.entries.map { |entry| [ entry.post.body, entry.reposter_id ] }).to eq([ [ "対象外のポスト", current_user.id ], [ "フォロー先のポスト", nil ] ])
      end

      it "タブの指定がなければリポストの行を含めない" do
        followed_post = followed_user.posts.create!(body: "フォロー先のポスト")
        Repost.create!(post: followed_post, user: followed_user)

        timeline = HomeTimeline.new(viewer: current_user, tab: nil, page: nil)

        expect(timeline.entries.map { |entry| [ entry.post.body, entry.reposter_id ] }).to eq([ [ "フォロー先のポスト", nil ] ])
      end

      it "投稿とリポストの合計が35件なら1ページ、36件なら2ページに分ける" do
        posts = Array.new(34) { |index| followed_user.posts.create!(body: "ポスト#{index}") }
        Repost.create!(post: posts.first, user: followed_user)
        expect(HomeTimeline.new(viewer: current_user, tab: "following", page: nil).last_page).to eq(1)

        Repost.create!(post: posts.first, user: current_user)
        expect(HomeTimeline.new(viewer: current_user, tab: "following", page: nil).last_page).to eq(2)
      end

      it "日時がすべて同じでも、重複や抜けなくページを分ける" do
        same_time = 1.day.ago
        expected_rows = Array.new(20) do |index|
          target = followed_user.posts.create!(body: "ポスト#{index}", created_at: same_time)
          reposters = [ current_user, followed_user, other_followed_user ]
          reposters.each { |reposter| Repost.create!(post: target, user: reposter, created_at: same_time) }
          [ nil, *reposters.map(&:id) ].map { |reposter_id| [ target.id, reposter_id ] }
        end.flatten(1)

        paged_rows = %w[1 2 3].flat_map do |page|
          HomeTimeline.new(viewer: current_user, tab: "following", page: page).entries.map { |entry| [ entry.post.id, entry.reposter_id ] }
        end

        expect(paged_rows).to match_array(expected_rows)
      end
    end

    context "1ページの件数" do
      let(:same_time) { 1.day.ago }
      let!(:posts) { Array.new(35) { |index| current_user.posts.create!(body: "ポスト#{index}", created_at: same_time) } }

      it "35件なら1ページに収める" do
        timeline = HomeTimeline.new(viewer: current_user, tab: nil, page: nil)

        expect(timeline.last_page).to eq(1)
        expect(timeline.entries.map(&:post)).to eq(posts.reverse)
      end

      it "36件なら重複や抜けなく2ページに分ける" do
        newest_post = current_user.posts.create!(body: "36件目のポスト", created_at: same_time)

        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: nil).last_page).to eq(2)
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "1").entries.map(&:post)).to eq([ newest_post, *posts.drop(1).reverse ])
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "2").entries.map(&:post)).to eq([ posts.first ])
      end

      it "フォロー中タブのページ数に対象外のポストを含めない" do
        not_followed_user.posts.create!(body: "対象外のポスト")

        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: nil).last_page).to eq(2)
        expect(HomeTimeline.new(viewer: current_user, tab: "following", page: nil).last_page).to eq(1)
      end
    end

    context "ページ番号の指定" do
      let(:post_count) { HomeTimeline::PER_PAGE * 11 }

      before do
        current_user.posts.insert_all!(Array.new(post_count) { |index| { body: "ポスト#{index}" } })
      end

      it "ページ指定がなければ先頭ページを返す" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: nil).current_page).to eq(1)
      end

      it "範囲内のページ番号を採用する" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "2").current_page).to eq(2)
      end

      it "数字で始まる不正な文字列では先頭ページを返す" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "2abc").current_page).to eq(1)
      end

      it "先頭より小さいページ番号を先頭に補正する" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "0").current_page).to eq(1)
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "-2").current_page).to eq(1)
      end

      it "末尾より大きいページ番号を末尾に補正する" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "12").current_page).to eq(11)
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "9" * 100).current_page).to eq(11)
      end
    end
  end

  describe "#pagination_items" do
    let(:post_count) { HomeTimeline::PER_PAGE * 11 }

    before do
      current_user.posts.insert_all!(Array.new(post_count) { |index| { body: "ポスト#{index}" } })
    end

    it "先頭ページでは後ろのページ番号の間に省略記号を入れる" do
      expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "1").pagination_items).to eq([ 1, 2, 3, :ellipsis, 11 ])
    end

    it "中央のページでは前後のページ番号の間に省略記号を入れる" do
      expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "6").pagination_items).to eq([ 1, :ellipsis, 4, 5, 6, 7, 8, :ellipsis, 11 ])
    end

    it "末尾ページでは前のページ番号の間に省略記号を入れる" do
      expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "11").pagination_items).to eq([ 1, :ellipsis, 9, 10, 11 ])
    end

    it "飛ばすページが1つでも省略記号を入れる" do
      expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "5").pagination_items).to eq([ 1, :ellipsis, 3, 4, 5, 6, 7, :ellipsis, 11 ])
    end

    context "全部で5ページの場合" do
      let(:post_count) { HomeTimeline::PER_PAGE * 5 }

      it "3ページ目では省略記号を入れずに全ページ番号を返す" do
        expect(HomeTimeline.new(viewer: current_user, tab: nil, page: "3").pagination_items).to eq([ 1, 2, 3, 4, 5 ])
      end
    end

    context "ポストがない場合" do
      let(:post_count) { 0 }

      it "1ページ目だけを返す" do
        timeline = HomeTimeline.new(viewer: current_user, tab: nil, page: nil)

        expect(timeline.current_page).to eq(1)
        expect(timeline.last_page).to eq(1)
        expect(timeline.pagination_items).to eq([ 1 ])
      end
    end
  end
end
