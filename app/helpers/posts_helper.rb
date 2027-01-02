module PostsHelper
  def post_time_tag(post)
    time_tag post.created_at, post_time_text(post.created_at), class: "small text-body-secondary"
  end

  private

  def post_time_text(time)
    now = Time.current
    elapsed = now - time

    if elapsed < 1.minute
      "たった今"
    elsif elapsed < 1.hour
      "#{(elapsed / 1.minute).floor}分前"
    elsif elapsed < 24.hours
      "#{(elapsed / 1.hour).floor}時間前"
    elsif time.year == now.year
      time.strftime("%-m月%-d日")
    else
      time.strftime("%Y年%-m月%-d日")
    end
  end
end
