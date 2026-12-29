class RepostsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post

  def create
    current_user.reposts.insert({ post_id: @post.id }, unique_by: [ :post_id, :user_id ], returning: false)
    redirect_to return_path, status: :see_other
  rescue ActiveRecord::InvalidForeignKey
    head :not_found
  end

  def destroy
    current_user.reposts.where(post_id: @post.id).delete_all
    redirect_to return_path, status: :see_other
  end

  private

  def set_post
    @post = Post.find(params[:post_id])
  end
end
