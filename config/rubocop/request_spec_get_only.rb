module RuboCop
  module Cop
    module RailsX
      # Do not send data-changing requests in examples under a GET endpoint describe.
      #
      # Requests in before blocks and helper methods, such as signing in, are not checked.
      #
      # Allowed:
      #   describe "GET /" do
      #     it "shows the like count" do
      #       Like.create!(post: other_post, user: user)
      #       get root_path
      #     end
      #   end
      #
      #   describe "POST /posts/:post_id/like" do
      #     it "increases the like count on the home page" do
      #       get root_path
      #       post post_like_path(other_post)
      #     end
      #   end
      #
      # Offenses:
      #   describe "GET /" do
      #     it "increases the like count" do
      #       get root_path
      #       post post_like_path(other_post)
      #     end
      #   end
      class RequestSpecGetOnly < Base
        MSG = "Do not call `%<method>s` in an example under `%<heading>s`. " \
              "The endpoint describe names the request under test, not the page where the user starts. " \
              "To test the result of this request, move the example under its own endpoint, " \
              'such as `describe "POST /posts/:post_id/like"`, and name the starting page in the context or it. ' \
              "To test what the page shows, set up the data with models, such as `Like.create!`, instead of a request."
        RESTRICT_ON_SEND = %i[post patch put delete].freeze

        # @!method example?(node)
        def_node_matcher :example?, "(any_block (send nil? :it ...) ...)"

        # @!method get_heading(node)
        def_node_matcher :get_heading, "(any_block (send nil? :describe (str $/\\AGET /) ...) ...)"

        def on_send(node)
          return unless node.receiver.nil? || node.receiver.self_type?
          return unless node.each_ancestor(:any_block).any? { |block| example?(block) }

          heading = node.each_ancestor(:any_block).filter_map { |block| get_heading(block) }.first
          return unless heading

          add_offense(node.loc.selector, message: format(MSG, method: node.method_name, heading: heading))
        end
      end
    end
  end
end
