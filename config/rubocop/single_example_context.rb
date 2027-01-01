module RuboCop
  module Cop
    module RailsX
      # Do not create a context for only one example. Put the setup and the condition in the it.
      #
      # A context that also has a nested group or shared examples is allowed,
      # and so is one that defines its examples in a loop.
      #
      # Allowed:
      #   it "redirects to sign in when signed out" do
      #     get edit_post_path(post)
      #   end
      #
      #   context "when signed in" do
      #     before { sign_in user }
      #
      #     it "shows the body"
      #     it "shows the save button"
      #   end
      #
      # Offenses:
      #   context "when signed in" do
      #     before { sign_in user }
      #
      #     it "shows the body"
      #   end
      class SingleExampleContext < Base
        MSG = "This context has only one example. Remove the context, move its setup into the it, " \
              "and include the condition in the it description."

        # @!method context_body(node)
        def_node_matcher :context_body, <<~PATTERN
          (any_block (send {nil? (const {nil? cbase} :RSpec)} {:context :fcontext :xcontext} ...) _ $_)
        PATTERN

        # @!method example?(node)
        def_node_matcher :example?, <<~PATTERN
          (send nil? {
            :it :fit :xit :example :fexample :xexample :specify :fspecify :xspecify :skip :pending :focus
          } ...)
        PATTERN

        # @!method group?(node)
        def_node_matcher :group?, <<~PATTERN
          (send nil? {
            :context :fcontext :xcontext :describe :fdescribe :xdescribe :example_group
            :include_examples :include_context :it_behaves_like :it_should_behave_like
          } ...)
        PATTERN

        # Blocks that run with each example, not while the group is defined.
        # @!method runtime_block?(node)
        def_node_matcher :runtime_block?, <<~PATTERN
          (any_block (send nil? {
            :let :let! :subject :subject! :before :after :around
            :prepend_before :append_before :prepend_after :append_after
          } ...) ...)
        PATTERN

        def on_block(node)
          body = context_body(node)
          return unless body

          declarations = declarations_in(body)
          return unless declarations.one? && example?(declarations.first)
          return unless directly_in?(body, declarations.first)

          add_offense(node.send_node)
        end
        alias on_numblock on_block
        alias on_itblock on_block

        private

        # Examples and groups declared in this context, without looking inside them.
        # Names such as "skip" and "context" can mean something else at run time.
        def declarations_in(node)
          return [] if node.any_def_type? || runtime_block?(node)

          send_node = node.any_block_type? ? node.send_node : node
          return [ send_node ] if example?(send_node) || group?(send_node)

          node.each_child_node.flat_map { |child| declarations_in(child) }
        end

        # False for an example in a loop, which can define more than one example.
        def directly_in?(body, example)
          statement = example.block_node || example
          statement.equal?(body) || (body.begin_type? && statement.parent.equal?(body))
        end
      end
    end
  end
end
