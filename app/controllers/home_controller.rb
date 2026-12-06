class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @timeline_filter = "following" if params[:timeline] == "following"
    posts = Post.newest_first
    posts = posts.for_following(current_user) if @timeline_filter
    @timeline = HomeTimeline.new(posts: posts, page: params[:page])
  end
end
