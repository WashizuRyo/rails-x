User.find_or_create_by!(email: "developer@example.test") do |user|
  user.password = "rails-x-dev-password"
end
