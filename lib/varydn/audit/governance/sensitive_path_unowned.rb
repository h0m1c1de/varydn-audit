module Varydn
  module Audit
    class Governance
      # 1. A sensitive file no CODEOWNERS rule gives an owner, so no one is
      # asked to review a change to it.
      class SensitivePathUnowned < Check
        ID = "sensitive_path_unowned".freeze
        TITLE = "Sensitive files have no code owner".freeze
        SEVERITY = "high".freeze
        LISTED = 20

        def call
          return not_applicable("No sensitive files were found") if context.sensitive_files.empty?

          exposed = exposures { |file| !owned?(file) }
          exposed.empty? ? passed : failed(exposed.map { |exposure| unowned(exposure) })
        end

        private

        def owned?(file)
          context.codeowners&.owned?(file)
        end

        def unowned(exposure)
          finding(
            file: exposure.example,
            scenario: "A PR from #{agent} touching #{code(exposure.example)} (#{exposure.label}) would request " \
                      "no owner's review, because #{why}.",
            evidence: evidence(exposure),
            remediation: "Give these files an owner in CODEOWNERS, such as " \
                         "`#{suggested_pattern(exposure.example)} @your-org/security`, and require code owner " \
                         "review on #{branch}."
          )
        end

        def evidence(exposure)
          { "sensitive_category" => exposure.category, "unowned_files" => exposure.files.first(LISTED),
            "unowned_count" => exposure.files.size, "codeowners" => context.codeowners&.path }
        end

        def why
          codeowners = context.codeowners
          return "the repository has no CODEOWNERS file" unless codeowners

          "no rule in #{codeowners.path} names an owner for it"
        end

        def suggested_pattern(file)
          "/#{File.dirname(file) == "." ? file : "#{File.dirname(file)}/"}"
        end
      end
    end
  end
end
