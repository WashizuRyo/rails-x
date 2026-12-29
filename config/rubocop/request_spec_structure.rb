module RuboCop
  module Cop
    module RailsX
      # Group request examples by HTTP method and path under RSpec.describe.
      #
      # Allowed:
      #   RSpec.describe "Profiles", type: :request do
      #     describe "GET /users/:id" do
      #       it "redirects guests to sign in"
      #
      #       context "when signed in" do
      #         it "shows the profile"
      #       end
      #     end
      #   end
      #
      # Offenses:
      #   RSpec.describe "Profiles", type: :request do
      #     it "shows the profile"    # An it goes under an endpoint describe or its context.
      #     describe "/users/:id" do  # The heading must include the HTTP method.
      #       it "shows the profile"
      #     end
      #     describe "GET /users?page=2" do  # Describe the query in a context or an it.
      #       it "shows the second page"
      #     end
      #   end
      class RequestSpecStructure < Base
        RESTRICT_ON_SEND = %i[
          describe context it example_group fdescribe xdescribe fcontext xcontext
          example specify fit xit fexample xexample fspecify xspecify
        ].freeze

        BLOCK_TYPES = %i[block numblock itblock].freeze
        ENDPOINT_HEADING = %r{\A(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) /(?!/)[^[:space:]#?]*\z}
        HEADING_MESSAGE = 'Use a fixed string in the form "HTTP_METHOD /path" without a query for the endpoint describe.'
        PLACEMENT_MESSAGES = {
          root: "Place RSpec.describe at the top level of the request spec.",
          describe: "Place the endpoint describe directly under RSpec.describe.",
          context: "Place context directly under an endpoint describe.",
          it: "Place it directly under an endpoint describe or its context.",
          unsupported: "Use RSpec.describe, describe, context, or it for request spec structure."
        }.freeze

        def_node_matcher :rspec_receiver?, "(const {nil? cbase} :RSpec)"

        def on_send(node)
          kind = declaration_kind(node)
          return unless kind

          unless valid_placement?(kind, enclosing_kind(node))
            add_offense(node.loc.selector, message: PLACEMENT_MESSAGES.fetch(kind))
            return
          end

          return unless kind == :describe

          heading = node.first_argument
          return if heading&.str_type? && ENDPOINT_HEADING.match?(heading.value)

          add_offense(heading || node.loc.selector, message: HEADING_MESSAGE)
        end

        private

        def declaration_kind(node)
          return unless node.send_type? && RESTRICT_ON_SEND.include?(node.method_name)

          if node.receiver.nil?
            %i[describe context it].include?(node.method_name) ? node.method_name : :unsupported
          elsif rspec_receiver?(node.receiver)
            node.method_name == :describe ? :root : :unsupported
          end
        end

        def enclosing_kind(node)
          scope = node.parent
          scope = scope.parent if scope && BLOCK_TYPES.include?(scope.type) && scope.children.first == node
          scope = scope.parent while scope&.begin_type?
          return unless scope
          return :other unless BLOCK_TYPES.include?(scope.type)

          declaration_kind(scope.children.first) || :other
        end

        def valid_placement?(kind, enclosing_kind)
          case kind
          when :root then enclosing_kind.nil?
          when :describe then enclosing_kind == :root
          when :context then enclosing_kind == :describe
          when :it then %i[describe context].include?(enclosing_kind)
          end
        end
      end
    end
  end
end
