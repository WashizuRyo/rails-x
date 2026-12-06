require "rails_helper"

RSpec.describe HomeTimeline, type: :model do
  let(:posts) { Post.none }
  let(:post_count) { 351 }

  before do
    allow(posts).to receive(:count).and_return(post_count)
  end

  describe "#pagination_items" do
    it "先頭ページでは後ろのページ番号の間に省略を入れる" do
      expect(described_class.new(posts: posts, page: "1").pagination_items).to eq([ 1, 2, 3, :ellipsis, 11 ])
    end

    it "中央のページでは前後のページ番号の間に省略を入れる" do
      expect(described_class.new(posts: posts, page: "6").pagination_items).to eq([ 1, :ellipsis, 4, 5, 6, 7, 8, :ellipsis, 11 ])
    end

    it "末尾ページでは前のページ番号の間に省略を入れる" do
      expect(described_class.new(posts: posts, page: "11").pagination_items).to eq([ 1, :ellipsis, 9, 10, 11 ])
    end

    it "飛ばすページが1つでも省略を入れる" do
      expect(described_class.new(posts: posts, page: "5").pagination_items).to eq([ 1, :ellipsis, 3, 4, 5, 6, 7, :ellipsis, 11 ])
    end

    context "ページ番号が連続している場合" do
      let(:post_count) { 175 }

      it "省略を入れずに全ページ番号を返す" do
        expect(described_class.new(posts: posts, page: "3").pagination_items).to eq([ 1, 2, 3, 4, 5 ])
      end
    end

    context "ポストがない場合" do
      let(:post_count) { 0 }

      it "1ページ目だけを返す" do
        timeline = described_class.new(posts: posts, page: nil)

        expect(timeline.current_page).to eq(1)
        expect(timeline.last_page).to eq(1)
        expect(timeline.pagination_items).to eq([ 1 ])
      end
    end
  end

  describe "#current_page" do
    it "ページ指定がなければ先頭ページを返す" do
      expect(described_class.new(posts: posts, page: nil).current_page).to eq(1)
    end

    it "範囲内のページ番号を採用する" do
      expect(described_class.new(posts: posts, page: "2").current_page).to eq(2)
    end

    it "数字で始まる不正な文字列では先頭ページを返す" do
      expect(described_class.new(posts: posts, page: "2abc").current_page).to eq(1)
    end

    it "先頭より小さいページ番号を先頭に補正する" do
      expect(described_class.new(posts: posts, page: "0").current_page).to eq(1)
      expect(described_class.new(posts: posts, page: "-2").current_page).to eq(1)
    end

    it "末尾より大きいページ番号を末尾に補正する" do
      expect(described_class.new(posts: posts, page: "12").current_page).to eq(11)
      expect(described_class.new(posts: posts, page: "9" * 100).current_page).to eq(11)
    end
  end
end
