users = (1..5).map do |number|
  User.find_or_create_by!(email: "timeline-#{number}@example.test") do |user|
    user.password = "rails-x-dev-password"
  end
end

users.each_with_index do |user, index|
  user.with_lock do
    (index + 1).step(351, users.size) do |number|
      user.posts.find_or_create_by!(body: "ページ送り確認用のポスト #{number}")
    end
  end
end
