if Rails.env.development?
  require_relative "seeds/development/user"
  require_relative "seeds/development/post"
  require_relative "seeds/development/follow"

  users = DevelopmentSeedUsers.create
  DevelopmentSeedPosts.create(users)
  DevelopmentSeedFollows.create(users)
end
