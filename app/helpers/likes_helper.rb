module LikesHelper
  def post_like_summaries(posts)
    Like.where(post_id: posts.map(&:id)).group(:post_id).pluck(
      :post_id, Arel.sql("COUNT(*)"), Arel.sql("BOOL_OR(user_id = ?)", current_user.id)
    ).to_h { |post_id, count, liked| [ post_id, [ count, liked ] ] }
  end
end
