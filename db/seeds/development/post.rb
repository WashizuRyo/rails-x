users = (1..5).map do |number|
  User.find_by!(email: "#{number}@example.test")
end

users.each_with_index do |user, index|
  user.with_lock do
    (index + 1).step(351, users.size) do |number|
      user.posts.find_or_create_by!(body: "ページ送り確認用のポスト #{number}")
    end
  end
end
