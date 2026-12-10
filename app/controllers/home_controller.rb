class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @tab = "following" if params[:tab] == "following"
    posts = Post.newest_first
    posts = posts.for_following(current_user) if @tab
    @timeline = HomeTimeline.new(posts: posts, page: params[:page])
  end
end
