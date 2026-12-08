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

          exposed = sensitive_files_by_category { |file| !owned?(file) }
          exposed.empty? ? passed : failed(exposed.map { |category, files| unowned(category, files) })
        end

        private

        def owned?(file)
          context.codeowners&.owned?(file)
        end

        def unowned(category, files)
          finding(
            file: files.first,
            scenario: "A PR from #{agent} touching #{code(files.first)} would request no owner's review, " \
                      "because #{why}.",
            evidence: { "sensitive_category" => category, "unowned_files" => files.first(LISTED),
                        "unowned_count" => files.size, "codeowners" => context.codeowners&.path },
            remediation: "Give these files an owner in CODEOWNERS, such as `#{suggested_pattern(files.first)} " \
                         "@your-org/security`, and require code owner review on #{branch}."
          )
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
