class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :return_path

  private

  def return_path
    path = url_from(params[:return_to])
    # url_from checks only the host, so it accepts javascript: and other ports.
    path&.match?(%r{\A/(?!/)}) ? path : root_path
  end
end
