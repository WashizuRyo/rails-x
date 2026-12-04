class PostsController < ApplicationController
  before_action :authenticate_user!

  def create
    @post = current_user.posts.build(params.expect(post: [ :body ]))

    if @post.save
      redirect_to root_path, notice: "ポストしました。", status: :see_other
    else
      @latest_post = current_user.posts.newest_first.first
      render "home/index", status: :unprocessable_content
    end
  end

  def destroy
    current_user.posts.find(params[:id]).destroy!
    redirect_to root_path, notice: "ポストを削除しました。", status: :see_other
  end
end
