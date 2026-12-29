class Repost < ApplicationRecord
  belongs_to :post
  belongs_to :user

  scope :for_following, ->(user) {
    followed_ids = user.outgoing_follows.select(:followed_id)
    where(user_id: followed_ids).or(where(user_id: user.id))
  }

  def self.summaries_for(posts, user:)
    where(post_id: posts.map(&:id)).group(:post_id).pluck(
      :post_id, Arel.sql("COUNT(*)"), Arel.sql("BOOL_OR(user_id = ?)", user.id)
    ).to_h { |post_id, count, reposted| [ post_id, [ count, reposted ] ] }
  end
end
