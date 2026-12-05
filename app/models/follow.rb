class Follow < ApplicationRecord
  belongs_to :follower, class_name: "User", inverse_of: :outgoing_follows
  belongs_to :followed, class_name: "User", inverse_of: :incoming_follows

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  validate :follower_and_followed_are_different

  private

  def follower_and_followed_are_different
    if follower == followed && follower.present?
      errors.add(:followed, "に自分自身を指定できません")
    end
  end
end
