class Post < ApplicationRecord
  MAX_BODY_LENGTH = 280

  belongs_to :user

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :for_following, ->(user) {
    followed_ids = user.outgoing_follows.select(:followed_id)
    where(user_id: followed_ids).or(where(user_id: user.id))
  }

  validates :body, presence: { message: "本文を入力してください。" },
                   length: { maximum: MAX_BODY_LENGTH, message: "%{count}文字以内で入力してください。" }

  before_update :mark_edited, if: :will_save_change_to_body?

  private

  def mark_edited
    self.edited = true
  end
end
