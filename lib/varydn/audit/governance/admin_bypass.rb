module Varydn
  module Audit
    class Governance
      # 5. Someone may merge past the requirements: repository admins they
      # do not bind, or apps and teams on a bypass list.
      class AdminBypass < Check
        ID = "admin_bypass".freeze
        TITLE = "Review requirements can be bypassed".freeze
        SEVERITY = "high".freeze
        BROAD_ACTORS = %w[Integration App Team].freeze
        REQUIREMENTS = {
          "pull_request" => "a pull request", "required_approvals" => "approving reviews",
          "code_owner_review" => "code owner review", "dismiss_stale_reviews" => "dismissal of stale approvals",
          "last_push_approval" => "approval of the last push", "status_checks" => "status checks"
        }.freeze

        def call
          unjudged || judge_bypass
        end

        private

        def unjudged
          return not_evaluated(context.github_reason) unless context.evaluated?
          return not_evaluated(context.unreadable_reason(protection["not_readable"])) if unreadable?

          not_applicable("#{branch} has no requirements to bypass") unless protection["effective"]
        end

        def judge_bypass
          findings = admin_findings + actor_findings
          return failed(findings) if findings.any?
          return not_evaluated(bypass_unreadable) if protection["effective_for_admins"].nil?

          passed
        end

        def protection
          context.protection
        end

        def unreadable?
          protection["status"] == "not_readable"
        end

        def admin_findings
          for_admins = protection["effective_for_admins"] or return []
          weaker = REQUIREMENTS.keys.select { |key| weaker?(protection["effective"][key], for_admins[key]) }
          weaker.empty? ? [] : [ admin_finding(weaker) ]
        end

        def admin_finding(weaker)
          finding(
            file: context.branch_location,
            scenario: "A repository admin could merge a PR from #{agent} touching #{code(context.example_path)} " \
                      "without #{weaker.map { |key| REQUIREMENTS.fetch(key) }.join(", ")}, because those " \
                      "requirements do not apply to admins.",
            evidence: { "weaker_for_admins" => weaker },
            remediation: "Turn on \"Do not allow bypassing the above settings\" in branch protection, or remove " \
                         "the admin role from the rulesets' bypass lists, for #{branch}."
          )
        end

        def actor_findings
          protection["bypass_actors"].select { |actor| BROAD_ACTORS.include?(actor["type"]) }.map do |actor|
            finding(
              file: context.branch_location,
              scenario: "#{actor_label(actor)} may bypass #{actor["source"]}, so a PR from #{agent} touching " \
                        "#{code(context.example_path)} could merge through it without the review it requires.",
              evidence: { "bypass_actor" => actor },
              remediation: "Remove #{actor_label(actor)} from the bypass list, or limit it to the people " \
                           "who must merge in an emergency."
            )
          end
        end

        def actor_label(actor)
          kind = actor["type"] == "Team" ? "The team" : "The GitHub App"
          "#{kind} #{actor["name"] || actor["id"]}"
        end

        def weaker?(required, for_admins)
          case required
          when true then for_admins != true
          when Integer then for_admins.to_i < required
          when Array then (required - Array(for_admins)).any?
          else false
          end
        end

        def bypass_unreadable
          hidden = protection["not_readable"].select { |part| part["part"].start_with?("bypass actors") }
          return "Who may bypass the rulesets is not readable" if hidden.empty?

          context.unreadable_reason(hidden)
        end
      end
    end
  end
end
