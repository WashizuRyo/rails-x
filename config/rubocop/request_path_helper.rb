require "digest"
require "securerandom"
require "set"

module RuboCop
  module Cop
    module RailsX
      # Pass a Rails path helper or a value named after one to request methods.
      #
      # Allowed:
      #   get user_path(user)
      #   user_path = "/users/#{user.id}xyz"
      #   get user_path
      #
      # Offenses:
      #   get "/users/#{user.id}"
      #   profile_path = user_path(user)
      #   get profile_path
      class RequestPathHelper < Base
        MSG = "Use a Rails path helper or a variable with the same name for `%<method>s`."
        RESTRICT_ON_SEND = %i[get post patch put delete head options].freeze

        def on_new_investigation
          @path_helpers = nil
        end

        def on_send(node)
          return unless node.receiver.nil? || node.receiver.self_type?

          path = node.first_argument
          return unless path

          name = case path.type
          when :send, :csend then path.method_name
          when :lvar then path.children.first
          end
          return if path_helpers.include?(name)

          add_offense(path, message: format(MSG, method: node.method_name))
        end

        def external_dependency_checksum
          Digest::SHA256.hexdigest(self.class.load_path_helpers.sort.join("\n"))
        end

        def self.load_path_helpers
          require_relative "../application"

          application = ::Rails.application
          unless application.initialized?
            # Parallel RuboCop workers must not share Rails' local secret file.
            application.config.secret_key_base = SecureRandom.hex(64)
            require_relative "../environment"
          end

          if application.reload_routes_unless_loaded || application.routes_reloader.execute_if_updated
            @route_syntax_error = nil
          end
          # Keep reporting the error until a successful reload restores the route set.
          raise RuboCop::Error, @route_syntax_error if @route_syntax_error

          application.routes.named_routes.helper_names.grep(/_path\z/).map(&:to_sym).to_set
        rescue SyntaxError => error
          @route_syntax_error = error.message
          raise RuboCop::Error, @route_syntax_error
        end

        private

        def path_helpers
          @path_helpers ||= self.class.load_path_helpers
        end
      end
    end
  end
end
