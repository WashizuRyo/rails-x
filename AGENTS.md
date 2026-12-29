## Project

このプロジェクトはRuby on Railsを使ってx.comのクローンアプリをつくっています。

## dev command

```sh
bin/rubocop -a
bin/rails zeitwerk:check
bundle exec rspec
```

## Request specの見出し

`spec/requests` の `describe` には、そのテストで確かめたいリクエストを `POST /posts/:post_id/like` のように、HTTPメソッドとルーティングのパスで書きます。

- データを変える操作を確かめるテストは、画面から操作する場合も、その操作のパスに書きます。どの画面から操作したかは `context` か `it` に書きます。
- 表示だけを確かめるテストは、その画面の `GET` のパスに書きます。
- ログインや画面を開くなどの準備と、結果を見るためのリクエストは、見出しの対象にしません。
- `?tab=following` のようなクエリは見出しに含めず、`context` か `it` に書きます。
