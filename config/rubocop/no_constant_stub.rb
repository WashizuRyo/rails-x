module RuboCop
  module Cop
    module RailsX
      # Use real constant values in specs instead of replacing constants.
      #
      # Allowed:
      #   let(:post_count) { HomeTimeline::PER_PAGE * 5 }
      #
      # Offenses:
      #   stub_const("HomeTimeline::PER_PAGE", 1)
      #   hide_const("HomeTimeline::PER_PAGE")
      class NoConstantStub < Base
        MSG = "Use the real constant instead of `%<method>s`."
        RESTRICT_ON_SEND = %i[stub_const hide_const].freeze

        def on_send(node)
          return unless node.receiver.nil? || node.receiver.self_type?

          add_offense(node, message: format(MSG, method: node.method_name))
        end
        alias on_csend on_send
      end
    end
  end
end
