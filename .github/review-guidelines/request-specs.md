# リクエストスペックのレビュー指針

HTMLから取得したパスは、対応するRailsのルートヘルパーと同じ名前のローカル変数に代入してから、リクエストに使ってください。

```ruby
edit_post_path = document.at_css(".post-actions a")["href"]
get edit_post_path
```

```ruby
posts_path = document.at_css("form:has(textarea)")["action"]
post posts_path, params: { post: { body: "新規投稿" } }
```

```ruby
post_path = document.at_css(".post-actions form")["action"]
delete post_path
```
