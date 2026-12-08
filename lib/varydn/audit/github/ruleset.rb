module Varydn
  module Audit
    module Github
      # One ruleset in force on a branch: its rules from the branch's
      # effective rules, and its name, enforcement and bypass actors from the
      # ruleset itself. GitHub omits bypass actors from a token that cannot
      # edit the ruleset, and `detail` is nil when the ruleset is not visible.
      class Ruleset
        ADMIN_ROLE_ID = 5

        attr_reader :id

        def initialize(id, rules, detail)
          @id = id
          @rules = rules
          @detail = detail
        end

        def source
          "ruleset #{id}"
        end

        def active?
          enforcement == "active"
        end

        def bypass_readable?
          !bypass.nil?
        end

        def visible?
          !@detail.nil?
        end

        def requirements
          Requirements.new(source:, **review_requirements, **check_requirements,
                           admins_bypass: bypass&.any? { |actor| admin?(actor) }, bypass_actors:)
        end

        def as_json
          {
            "id" => id, "name" => @detail&.fetch("name", nil), "source" => @rules.first["ruleset_source"],
            "source_type" => @rules.first["ruleset_source_type"], "enforcement" => enforcement,
            "rules" => @rules.map { |rule| rule["type"] }.uniq.sort
          }
        end

        private

        # The branch rules endpoint lists rules from rulesets in force, so a
        # ruleset whose detail is hidden is taken as active.
        def enforcement
          @detail ? @detail["enforcement"] : "active"
        end

        def bypass
          @detail&.fetch("bypass_actors", nil)
        end

        def parameters(type)
          @rules.select { |rule| rule["type"] == type }.map { |rule| rule.fetch("parameters", {}) }
        end

        def review_requirements
          reviews = parameters("pull_request")
          {
            pull_request: reviews.any?,
            required_approvals: reviews.map { |review| review["required_approving_review_count"].to_i }.max.to_i,
            code_owner_review: set_in_any?(reviews, "require_code_owner_review"),
            dismiss_stale_reviews: set_in_any?(reviews, "dismiss_stale_reviews_on_push"),
            last_push_approval: set_in_any?(reviews, "require_last_push_approval")
          }
        end

        def check_requirements
          checks = parameters("required_status_checks")
          contexts = checks.flat_map { |check| check.fetch("required_status_checks", []) }
          { status_checks: contexts.map { |required| required["context"] },
            strict_status_checks: set_in_any?(checks, "strict_required_status_checks_policy") }
        end

        def set_in_any?(parameters, key)
          parameters.any? { |parameter| parameter[key] == true }
        end

        def bypass_actors
          Array(bypass).map do |actor|
            { "source" => source, "type" => actor["actor_type"], "id" => actor["actor_id"],
              "mode" => actor["bypass_mode"] }
          end
        end

        def admin?(actor)
          actor["actor_type"] == "OrganizationAdmin" ||
            (actor["actor_type"] == "RepositoryRole" && actor["actor_id"] == ADMIN_ROLE_ID)
        end
      end
    end
  end
end
