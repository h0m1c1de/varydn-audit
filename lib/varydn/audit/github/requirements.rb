module Varydn
  module Audit
    module Github
      # What one source of protection (classic protection or a ruleset)
      # requires before a change reaches the branch, and whether repository
      # admins are held to it. `admins_bypass` is nil when the token cannot
      # read who may bypass.
      Requirements = Data.define(
        :source, :pull_request, :required_approvals, :code_owner_review, :dismiss_stale_reviews,
        :last_push_approval, :status_checks, :strict_status_checks, :admins_bypass, :bypass_actors
      ) do
        def initialize(source:, pull_request: false, required_approvals: 0, code_owner_review: false,
                       dismiss_stale_reviews: false, last_push_approval: false, status_checks: [],
                       strict_status_checks: false, admins_bypass: false, bypass_actors: [])
          super
        end

        # The strictest of each requirement across the sources that bind.
        # GitHub enforces every source at once, so a change must satisfy all
        # of them; the effective view is their union.
        def self.merge(sources)
          {
            "pull_request" => any?(sources, :pull_request),
            "required_approvals" => sources.map(&:required_approvals).max.to_i,
            "code_owner_review" => any?(sources, :code_owner_review),
            "dismiss_stale_reviews" => any?(sources, :dismiss_stale_reviews),
            "last_push_approval" => any?(sources, :last_push_approval),
            "status_checks" => sources.flat_map(&:status_checks).uniq.sort,
            "strict_status_checks" => any?(sources, :strict_status_checks),
            "sources" => sources.map(&:source)
          }
        end

        # What still binds a repository admin, or nil when a source's bypass
        # list is unreadable, since the answer then is not known.
        def self.merge_for_admins(sources)
          return if sources.any? { |source| source.admins_bypass.nil? }

          merge(sources.reject(&:admins_bypass))
        end

        def self.any?(sources, requirement)
          sources.any?(&requirement)
        end
      end
    end
  end
end
