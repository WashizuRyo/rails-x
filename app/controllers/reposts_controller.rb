class RepostsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post

  def create
    current_user.reposts.find_or_create_by!(post: @post)
    redirect_to return_path, status: :see_other
  end

  def destroy
    current_user.reposts.destroy_by(post: @post)
    redirect_to return_path, status: :see_other
  end

  private

  def set_post
    @post = Post.find(params[:post_id])
  end
end
