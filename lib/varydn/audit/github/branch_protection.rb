module Varydn
  module Audit
    module Github
      # What protects the default branch: classic branch protection and the
      # rulesets in force on it, merged into the one view GitHub enforces.
      #
      # A part the token cannot read is listed under `not_readable` with the
      # permission it needs and is never taken as absent. Only GitHub's own
      # "Branch not protected" means there is no classic protection.
      class BranchProtection
        NOT_PROTECTED = "Branch not protected".freeze
        PLAN_UNAVAILABLE = /upgrade to github|make this repository public/i
        CLASSIC_PERMISSION = "Administration: read".freeze
        RULES_PERMISSION = "Metadata: read".freeze
        BYPASS_PERMISSION = "Administration: read".freeze

        def initialize(client, slug, branch)
          @client = client
          @slug = slug
          @branch = branch
          @not_readable = []
        end

        def as_json
          classic_state, classic = classic_protection
          rules_state, rulesets = rulesets_in_force
          sources = [ classic&.requirements, *rulesets.select(&:active?).map(&:requirements) ].compact

          {
            "branch" => @branch, "status" => status(sources), "complete" => @not_readable.empty?,
            "classic" => { "state" => classic_state, "enforce_admins" => classic&.enforce_admins? }.compact,
            "rulesets" => { "state" => rules_state, "in_force" => rulesets.map(&:as_json) },
            **effective(sources), "not_readable" => @not_readable
          }
        end

        private

        def status(sources)
          return "protected" if sources.any?

          @not_readable.empty? ? "unprotected" : "not_readable"
        end

        def effective(sources)
          return { "effective" => nil, "effective_for_admins" => nil, "bypass_actors" => [] } if sources.empty?

          { "effective" => Requirements.merge(sources),
            "effective_for_admins" => Requirements.merge_for_admins(sources),
            "bypass_actors" => sources.flat_map(&:bypass_actors).sort_by { |actor| actor.values.map(&:to_s) } }
        end

        def classic_protection
          [ "present", ClassicProtection.new(@client.get("repos/#{@slug}/branches/#{branch_segment}/protection")) ]
        rescue HTTPError => error
          return [ "absent", nil ] if error.status == 404 && error.github_message == NOT_PROTECTED

          [ unreadable_state(error, "classic branch protection", CLASSIC_PERMISSION), nil ]
        end

        def rulesets_in_force
          rules = @client.paginate("repos/#{@slug}/rules/branches/#{branch_segment}").to_a
          rulesets = rules.group_by { |rule| rule["ruleset_id"] }.sort.map do |id, ruleset_rules|
            Ruleset.new(id, ruleset_rules, ruleset_detail(id)).tap { |ruleset| note_hidden_bypass(ruleset) }
          end
          [ rulesets.any? ? "present" : "absent", rulesets ]
        rescue HTTPError => error
          [ unreadable_state(error, "rulesets", RULES_PERMISSION), [] ]
        end

        def ruleset_detail(id)
          @client.get("repos/#{@slug}/rulesets/#{id}", includes_parents: true)
        rescue HTTPError => error
          raise unless error.not_readable?
        end

        def note_hidden_bypass(ruleset)
          return if ruleset.bypass_readable?

          @not_readable << {
            "part" => "bypass actors of #{ruleset.source}", "status" => ruleset.visible? ? 200 : 404,
            "permission" => BYPASS_PERMISSION,
            "message" => ruleset.visible? ? "GitHub omits bypass actors for this token" : "the ruleset is not visible"
          }
        end

        # A plan that cannot enforce protection is an answer, not a gap: the
        # branch has none. Anything else unreadable is recorded as unknown.
        def unreadable_state(error, part, permission)
          return "unavailable_on_plan" if error.status == 403 && error.github_message.to_s.match?(PLAN_UNAVAILABLE)
          raise error unless error.not_readable?

          @not_readable << { "part" => part, "status" => error.status,
                             "permission" => Github.permission_names(error.accepted_permissions) || permission,
                             "message" => error.github_message }
          "not_readable"
        end

        def branch_segment
          URI.encode_uri_component(@branch)
        end
      end
    end
  end
end
