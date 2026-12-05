if Rails.env.development?
  load Rails.root.join("db/seeds/development/user.rb")
  load Rails.root.join("db/seeds/development/post.rb")
end
