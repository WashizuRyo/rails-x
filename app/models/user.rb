class User < ApplicationRecord
  has_many :posts, dependent: :destroy
  has_many :likes
  has_many :reposts
  has_many :outgoing_follows, class_name: "Follow", foreign_key: :follower_id, inverse_of: :follower
  has_many :incoming_follows, class_name: "Follow", foreign_key: :followed_id, inverse_of: :followed
  has_many :following, through: :outgoing_follows, source: :followed
  has_many :followers, through: :incoming_follows, source: :follower

  # Include default devise modules. Others available are:
  # :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable, :confirmable

  # Name the password fields in errors as the screens do: "password" on sign-up,
  # and "new password" on the screens where existing users change it.
  def self.human_attribute_name(attribute, options = {})
    attribute = "new_#{attribute}" if options[:base]&.persisted? && attribute.to_s.in?(%w[password password_confirmation])
    super
  end
end
