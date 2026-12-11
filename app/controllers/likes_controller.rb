class LikesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post

  def create
    current_user.likes.insert({ post_id: @post.id }, unique_by: [ :post_id, :user_id ], returning: false)
    redirect_to return_path, status: :see_other
  rescue ActiveRecord::InvalidForeignKey
    head :not_found
  end

  def destroy
    current_user.likes.where(post_id: @post.id).delete_all
    redirect_to return_path, status: :see_other
  end

  private

  def set_post
    @post = Post.find(params[:post_id])
  end

  def return_path
    return user_path(@post.user_id) if params[:from] == "profile"

    tab = "following" if params[:tab] == "following"
    page = params[:page] if params[:page].is_a?(String)
    root_path(tab: tab, page: page)
  end
end
