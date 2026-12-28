require "rails_helper"

RSpec.describe HomeTimeline, type: :model do
  let(:viewer) { User.create!(email: "viewer@example.com", password: "password123") }
  let(:followed_user) { User.create!(email: "followed@example.com", password: "password123") }
  let(:other_user) { User.create!(email: "other@example.com", password: "password123") }

  describe ".normalize_tab" do
    it "フォロー中タブの指定だけを採用する" do
      expect(HomeTimeline.normalize_tab("following")).to eq("following")
      expect(HomeTimeline.normalize_tab(nil)).to be_nil
      expect(HomeTimeline.normalize_tab("unknown")).to be_nil
      expect(HomeTimeline.normalize_tab([ "following" ])).to be_nil
    end
  end

  describe "#posts" do
    context "表示対象と並び順" do
      let(:same_time) { 1.day.ago }
      let!(:followed_post) { followed_user.posts.create!(body: "フォロー先のポスト", created_at: same_time) }
      let!(:own_post) { viewer.posts.create!(body: "自分のポスト", created_at: same_time) }
      let!(:old_post) { followed_user.posts.create!(body: "古いポスト", created_at: 2.days.ago) }
      let!(:other_post) { other_user.posts.create!(body: "フォローしていないユーザーのポスト") }

      before { viewer.outgoing_follows.create!(followed: followed_user) }

      it "タブの指定がなければ全ユーザーのポストを日時とIDの降順で返す" do
        timeline = HomeTimeline.new(viewer: viewer, tab: nil, page: nil)

        expect(timeline.tab).to be_nil
        expect(timeline.posts).to eq([ other_post, own_post, followed_post, old_post ])
      end

      it "フォロー中タブでは自分とフォロー先のポストだけを日時とIDの降順で返す" do
        timeline = HomeTimeline.new(viewer: viewer, tab: "following", page: nil)

        expect(timeline.tab).to eq("following")
        expect(timeline.posts).to eq([ own_post, followed_post, old_post ])
      end

      it "不正なタブの指定では全ユーザーのポストを返す" do
        timeline = HomeTimeline.new(viewer: viewer, tab: "unknown", page: nil)

        expect(timeline.tab).to be_nil
        expect(timeline.posts).to eq([ other_post, own_post, followed_post, old_post ])
      end
    end

    context "ページの境目" do
      let(:same_time) { 1.day.ago }
      let!(:posts) { Array.new(35) { |index| viewer.posts.create!(body: "ポスト#{index}", created_at: same_time) } }

      it "35件なら1ページに収める" do
        timeline = HomeTimeline.new(viewer: viewer, tab: nil, page: nil)

        expect(timeline.last_page).to eq(1)
        expect(timeline.posts).to eq(posts.reverse)
      end

      it "36件なら重複や抜けなく2ページに分ける" do
        newest_post = viewer.posts.create!(body: "36件目のポスト", created_at: same_time)

        expect(HomeTimeline.new(viewer: viewer, tab: nil, page: nil).last_page).to eq(2)
        expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "1").posts).to eq([ newest_post, *posts.drop(1).reverse ])
        expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "2").posts).to eq([ posts.first ])
      end

      it "フォロー中タブのページ数に対象外のポストを含めない" do
        other_user.posts.create!(body: "対象外のポスト")

        expect(HomeTimeline.new(viewer: viewer, tab: nil, page: nil).last_page).to eq(2)
        expect(HomeTimeline.new(viewer: viewer, tab: "following", page: nil).last_page).to eq(1)
      end
    end
  end

  describe "#pagination_items" do
    let(:post_count) { 351 }

    before do
      viewer.posts.insert_all!(Array.new(post_count) { |index| { body: "ポスト#{index}" } })
    end

    it "先頭ページでは後ろのページ番号の間に省略を入れる" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "1").pagination_items).to eq([ 1, 2, 3, :ellipsis, 11 ])
    end

    it "中央のページでは前後のページ番号の間に省略を入れる" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "6").pagination_items).to eq([ 1, :ellipsis, 4, 5, 6, 7, 8, :ellipsis, 11 ])
    end

    it "末尾ページでは前のページ番号の間に省略を入れる" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "11").pagination_items).to eq([ 1, :ellipsis, 9, 10, 11 ])
    end

    it "飛ばすページが1つでも省略を入れる" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "5").pagination_items).to eq([ 1, :ellipsis, 3, 4, 5, 6, 7, :ellipsis, 11 ])
    end

    context "ページ番号が連続している場合" do
      let(:post_count) { 175 }

      it "省略を入れずに全ページ番号を返す" do
        expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "3").pagination_items).to eq([ 1, 2, 3, 4, 5 ])
      end
    end

    context "ポストがない場合" do
      let(:post_count) { 0 }

      it "1ページ目だけを返す" do
        timeline = HomeTimeline.new(viewer: viewer, tab: nil, page: nil)

        expect(timeline.current_page).to eq(1)
        expect(timeline.last_page).to eq(1)
        expect(timeline.pagination_items).to eq([ 1 ])
      end
    end
  end

  describe "#current_page" do
    let(:post_count) { 351 }

    before do
      viewer.posts.insert_all!(Array.new(post_count) { |index| { body: "ポスト#{index}" } })
    end

    it "ページ指定がなければ先頭ページを返す" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: nil).current_page).to eq(1)
    end

    it "範囲内のページ番号を採用する" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "2").current_page).to eq(2)
    end

    it "数字で始まる不正な文字列では先頭ページを返す" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "2abc").current_page).to eq(1)
    end

    it "先頭より小さいページ番号を先頭に補正する" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "0").current_page).to eq(1)
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "-2").current_page).to eq(1)
    end

    it "末尾より大きいページ番号を末尾に補正する" do
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "12").current_page).to eq(11)
      expect(HomeTimeline.new(viewer: viewer, tab: nil, page: "9" * 100).current_page).to eq(11)
    end
  end
end
