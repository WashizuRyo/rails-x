class HomeController < ApplicationController
  def index
    return unless user_signed_in?

    @post = Post.new
    @timeline = HomeTimeline.new(viewer: current_user, tab: params[:tab], page: params[:page])
  end
end
