module RuboCop
  module Cop
    module RailsX
      # Write the steps of a request spec directly in each example instead of in helper methods,
      # so that an example can be read from top to bottom.
      #
      # Helpers in spec/support are not checked. Use them only for setup that several spec files share.
      #
      # Allowed:
      #   it "signs in with the new password" do
      #     post user_session_path, params: { user: { email: "a@example.com", password: "new-password" } }
      #   end
      #
      # Offenses:
      #   it "signs in with the new password" do
      #     log_in("a@example.com", "new-password")
      #   end
      #
      #   def log_in(email, password)
      #     post user_session_path, params: { user: { email:, password: } }
      #   end
      class RequestSpecNoHelperMethod < Base
        MSG = "Do not define `%<method>s` in a request spec. Write its steps directly in each example, " \
              "even if they repeat. Put setup in spec/support only if several spec files use it."

        def on_def(node)
          add_offense(node.loc.keyword.join(node.loc.name), message: format(MSG, method: node.method_name))
        end
        alias on_defs on_def
      end
    end
  end
end
