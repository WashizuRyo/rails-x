class HomeTimeline
  PER_PAGE = 35

  attr_reader :current_page, :last_page, :posts

  def initialize(page)
    @last_page = [ Post.count.ceildiv(PER_PAGE), 1 ].max
    requested_page = Integer(page, 10, exception: false) if page.is_a?(String)
    @current_page = (requested_page || 1).clamp(1, last_page)
    @posts = Post.newest_first.limit(PER_PAGE).offset((current_page - 1) * PER_PAGE)
  end

  def page_numbers
    first_neighbor = [ current_page - 2, 1 ].max
    last_neighbor = [ current_page + 2, last_page ].min

    [ 1, *(first_neighbor..last_neighbor), last_page ].uniq
  end
end
