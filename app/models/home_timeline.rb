class HomeTimeline
  PER_PAGE = 35
  ELLIPSIS = :ellipsis

  attr_reader :current_page, :entries, :last_page, :tab

  def self.normalize_tab(value)
    "following" if value == "following"
  end

  def initialize(viewer:, tab:, page:)
    @tab = self.class.normalize_tab(tab)
    feed =
      if @tab
        TimelineFeed.new(posts: Post.for_following(viewer), reposts: Repost.for_following(viewer))
      else
        TimelineFeed.new(posts: Post.all)
      end

    @last_page = [ feed.count.ceildiv(PER_PAGE), 1 ].max
    requested_page = Integer(page, 10, exception: false) if page.is_a?(String)
    @current_page = (requested_page || 1).clamp(1, last_page)
    @entries = feed.entries(limit: PER_PAGE, offset: (current_page - 1) * PER_PAGE)
  end

  def pagination_items
    first_neighbor = [ current_page - 2, 1 ].max
    last_neighbor = [ current_page + 2, last_page ].min
    numbers = [ 1, *(first_neighbor..last_neighbor), last_page ].uniq

    numbers.each_cons(2).each_with_object([ numbers.first ]) do |(previous, number), items|
      items << ELLIPSIS if number - previous > 1
      items << number
    end
  end
end
