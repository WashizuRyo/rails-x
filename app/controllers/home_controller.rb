class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @latest_post = current_user.posts.newest_first.first
  end
end
