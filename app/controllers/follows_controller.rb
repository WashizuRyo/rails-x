class FollowsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_followed

  def create
    current_user.outgoing_follows.find_or_create_by!(followed: @followed)
    redirect_to user_path(@followed), status: :see_other
  rescue ActiveRecord::RecordInvalid
    head 422
  end

  def destroy
    current_user.outgoing_follows.destroy_by(followed: @followed)
    redirect_to user_path(@followed), status: :see_other
  end

  private

  def set_followed
    @followed = User.find(params[:user_id])
  end
end
