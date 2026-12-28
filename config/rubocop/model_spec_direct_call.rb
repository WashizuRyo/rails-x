module RuboCop
  module Cop
    module RailsX
      # Call the described class directly in model specs, not through a helper method.
      #
      # Allowed:
      #   RSpec.describe HomeTimeline, type: :model do
      #     it "returns the first page" do
      #       timeline = HomeTimeline.new(viewer: user, tab: nil, page: nil)
      #     end
      #   end
      #
      # Offenses:
      #   RSpec.describe HomeTimeline, type: :model do
      #     def build_timeline(page: nil)
      #       HomeTimeline.new(viewer: user, tab: nil, page: page)
      #     end
      #   end
      class ModelSpecDirectCall < Base
        MSG = "Call `%<class_name>s` directly in each example instead of wrapping it in `%<method>s`."

        def_node_matcher :described_class_name, <<~PATTERN
          (any_block (send {nil? (const {nil? cbase} :RSpec)} {:describe :context} $const ...) ...)
        PATTERN

        def_node_matcher :described_class_call?, "(call {nil? self} :described_class)"

        def on_def(node)
          described = node.each_ancestor(:any_block).filter_map { |block| described_class_name(block) }.first
          return unless described

          class_name = described.const_name
          return unless node.each_descendant(:call).any? { |call| calls_class?(call, class_name) }

          add_offense(node.loc.name, message: format(MSG, class_name: class_name, method: node.method_name))
        end
        alias on_defs on_def

        private

        def calls_class?(call, class_name)
          receiver = call.receiver
          return false unless receiver

          (receiver.const_type? && receiver.const_name == class_name) ||
            described_class_call?(receiver)
        end
      end
    end
  end
end
