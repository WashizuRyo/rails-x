class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @posts = Post.newest_first
  end
end
