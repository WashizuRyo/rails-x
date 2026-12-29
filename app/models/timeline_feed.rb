# Lists posts and reposts together, one entry per event, newest first.
class TimelineFeed
  # reposter_id is nil when the entry is the original post.
  Entry = Data.define(:post, :reposter_id)

  def initialize(posts:, reposts: nil)
    @posts = posts
    @reposts = reposts
  end

  def count
    @posts.count + (@reposts&.count || 0)
  end

  def entries(limit: nil, offset: nil)
    Post.joins("INNER JOIN (#{events_sql}) events ON events.post_id = posts.id")
        .select("posts.*", "events.reposter_id")
        .order(Arel.sql("events.occurred_at DESC, posts.id DESC, events.reposter_id DESC NULLS LAST"))
        .limit(limit).offset(offset)
        .map { |post| Entry.new(post: post, reposter_id: post[:reposter_id]) }
  end

  private

  def events_sql
    [
      @posts.select("posts.id AS post_id", "NULL::bigint AS reposter_id", "posts.created_at AS occurred_at"),
      @reposts&.select("reposts.post_id", "reposts.user_id AS reposter_id", "reposts.created_at AS occurred_at")
    ].compact.map(&:to_sql).join(" UNION ALL ")
  end
end
