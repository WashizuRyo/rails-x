(1..5).each do |number|
  User.find_or_create_by!(email: "#{number}@example.test") do |user|
    user.password = "rails-x-dev-password"
  end
end
