module Varydn
  module Audit
    module Github
      # A classic branch protection response, read as Requirements. Without
      # enforce_admins, admins are held to none of it.
      class ClassicProtection
        ALLOWANCES = { "users" => %w[User login], "teams" => %w[Team slug], "apps" => %w[App slug] }.freeze

        def initialize(body)
          @body = body
          @reviews = body["required_pull_request_reviews"] || {}
          @checks = body["required_status_checks"] || {}
        end

        def requirements
          Requirements.new(source: "classic", **review_requirements, **check_requirements,
                           admins_bypass: !enforce_admins?, bypass_actors:)
        end

        def enforce_admins?
          @body.dig("enforce_admins", "enabled") == true
        end

        private

        def review_requirements
          {
            pull_request: @body.key?("required_pull_request_reviews"),
            required_approvals: @reviews["required_approving_review_count"].to_i,
            code_owner_review: @reviews["require_code_owner_reviews"] == true,
            dismiss_stale_reviews: @reviews["dismiss_stale_reviews"] == true,
            last_push_approval: @reviews["require_last_push_approval"] == true
          }
        end

        # `contexts` is deprecated in favour of `checks`; either may be set.
        def check_requirements
          contexts = @checks.fetch("checks", []).map { |check| check["context"] } | @checks.fetch("contexts", [])
          { status_checks: contexts, strict_status_checks: @checks["strict"] == true }
        end

        def bypass_actors
          allowances = @reviews.fetch("bypass_pull_request_allowances", {})
          ALLOWANCES.flat_map do |key, (type, name)|
            allowances.fetch(key, []).map { |actor| { "source" => "classic", "type" => type, "name" => actor[name] } }
          end
        end
      end
    end
  end
end
