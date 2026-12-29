class UsersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_user

  def show
    @entries = TimelineFeed.new(posts: @user.posts, reposts: @user.reposts).entries
    @following = current_user != @user && current_user.outgoing_follows.exists?(followed: @user)
  end

  def following
    render :follow_list, locals: {
      users: @user.following.merge(Follow.newest_first),
      heading: "フォロー中",
      empty_message: "フォロー中のユーザはいません"
    }
  end

  def followers
    render :follow_list, locals: {
      users: @user.followers.merge(Follow.newest_first),
      heading: "フォロワー",
      empty_message: "フォロワーはいません"
    }
  end

  private

  def set_user
    @user = User.find(params[:id])
  end
end
