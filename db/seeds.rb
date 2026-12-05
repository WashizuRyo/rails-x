if Rails.env.development?
  load Rails.root.join("db/seeds/development_user.rb")
  load Rails.root.join("db/seeds/development_timeline.rb")
end
