class PostsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post_navigation, only: [ :edit, :update, :destroy ]

  def create
    @post = current_user.posts.build(post_params)

    if @post.save
      redirect_to root_path(tab: home_tab), notice: "ポストしました。", status: :see_other
    else
      @timeline = HomeTimeline.new(viewer: current_user, tab: params[:tab], page: params[:page])
      render "home/index", status: :unprocessable_content
    end
  end

  def edit
    @post = current_user.posts.find(params[:id])
  end

  def update
    @post = current_user.posts.find(params[:id])

    if @post.with_lock { @post.update(post_params) }
      redirect_to @post_return_path, notice: "投稿を編集しました", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    current_user.posts.find(params[:id]).destroy!
    redirect_to @post_return_path, notice: "ポストを削除しました。", status: :see_other
  end

  private

  def set_post_navigation
    if params[:from] == "profile"
      @post_navigation = { from: "profile" }
      @post_return_path = user_path(current_user)
    else
      page = params[:page] if params[:page].is_a?(String)
      @post_navigation = { tab: home_tab, page: page }.compact
      @post_return_path = root_path(**@post_navigation)
    end
  end

  def home_tab
    HomeTimeline.normalize_tab(params[:tab])
  end

  def post_params
    params.expect(post: [ :body ])
  end
end
