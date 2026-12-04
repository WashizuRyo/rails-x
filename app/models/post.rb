class Post < ApplicationRecord
  MAX_BODY_LENGTH = 280

  belongs_to :user

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  validates :body, presence: { message: "本文を入力してください。" },
                   length: { maximum: MAX_BODY_LENGTH, message: "%{count}文字以内で入力してください。" }

  before_update :mark_edited, if: :will_save_change_to_body?

  private

  def mark_edited
    self.edited = true
  end
end
