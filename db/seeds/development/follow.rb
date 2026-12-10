module DevelopmentSeedFollows
  FOLLOWED_USER_NUMBERS = [
    [ 2, 3, 4 ],
    [ 1, 5 ],
    [ 2, 5 ],
    [ 3 ],
    []
  ].freeze

  def self.create(users)
    users.zip(FOLLOWED_USER_NUMBERS).each do |follower, followed_numbers|
      followed_numbers.each do |number|
        follower.outgoing_follows.find_or_create_by!(followed: users.fetch(number - 1))
      end
    end
  end
end
