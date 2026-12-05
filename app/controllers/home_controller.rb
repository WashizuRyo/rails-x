class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @timeline = HomeTimeline.new(params[:page])
  end
end
