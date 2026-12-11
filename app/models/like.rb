class Like < ApplicationRecord
  belongs_to :post
  belongs_to :user

  def self.summaries_for(posts, user:)
    where(post_id: posts.map(&:id)).group(:post_id).pluck(
      :post_id, Arel.sql("COUNT(*)"), Arel.sql("BOOL_OR(user_id = ?)", user.id)
    ).to_h { |post_id, count, liked| [ post_id, [ count, liked ] ] }
  end
end
