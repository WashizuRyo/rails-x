module HomeTimelineContext
  private

  def home_timeline_filter
    "following" if params[:timeline] == "following"
  end

  def load_home_timeline
    @timeline_filter = home_timeline_filter
    posts = Post.newest_first
    posts = posts.for_following(current_user) if @timeline_filter
    @timeline = HomeTimeline.new(posts: posts, page: params[:page])
  end
end
