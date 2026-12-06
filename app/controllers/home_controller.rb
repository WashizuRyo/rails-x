class HomeController < ApplicationController
  include HomeTimelineContext

  def index
    return unless user_signed_in?

    @post = Post.new
    load_home_timeline
  end
end
