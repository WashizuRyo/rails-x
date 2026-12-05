users = (1..5).map do |number|
  User.find_by!(email: "#{number}@example.test")
end

users.each_with_index do |user, index|
  user.with_lock do
    (index + 1).step(351, users.size) do |number|
      body = "ページネーション確認用のポスト #{number}"
      post = user.posts.find_by(body: body) ||
        user.posts.find_or_initialize_by(body: "ページ送り確認用のポスト #{number}")
      post.update!(body: body)
    end
  end
end
