require "rails_helper"

RSpec.describe Post, type: :model do
  describe "バリデーション" do
    let(:user) { User.new(email: "author@example.com", password: "password123") }

    it "空欄を許可しない" do
      post_record = user.posts.build(body: "")

      expect(post_record).not_to be_valid
      expect(post_record.errors).to be_of_kind(:body, :blank)
    end

    it "空白だけの本文を許可しない" do
      post_record = user.posts.build(body: " \t　")

      expect(post_record).not_to be_valid
      expect(post_record.errors).to be_of_kind(:body, :blank)
    end

    it "改行だけの本文を許可しない" do
      post_record = user.posts.build(body: "\n")

      expect(post_record).not_to be_valid
      expect(post_record.errors).to be_of_kind(:body, :blank)
    end

    it "280文字の本文を許可する" do
      post_record = user.posts.build(body: "あ" * 280)

      expect(post_record).to be_valid
    end

    it "281文字の本文を許可しない" do
      post_record = user.posts.build(body: "あ" * 281)

      expect(post_record).not_to be_valid
      expect(post_record.errors).to be_of_kind(:body, :too_long)
    end
  end
end
