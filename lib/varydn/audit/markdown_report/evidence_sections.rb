module Varydn
  module Audit
    class MarkdownReport
      # The sections that lay out what the assessment read: the sensitive
      # path map, the agent inventory, the pull request sample and the control
      # mapping.
      module EvidenceSections
        include Copy

        private

        def sensitive_path_map
          paths = view.sensitive_paths
          body = case paths.fetch("status")
                 when "not_evaluated" then "Not evaluated."
                 when "none_found" then "No sensitive paths found."
                 else "#{SENSITIVE_PATHS_INTRO}\n\n#{sensitive_path_table(paths.fetch("entries"))}"
                 end

          [ "## Sensitive path map", body, unread_inputs(paths.fetch("problems")) ].compact.join("\n\n")
        end

        def sensitive_path_table(entries)
          rows = entries.map do |entry|
            [ view.category_label(entry["category"]), cell(code(entry["glob"])),
              cell(entry["reasons"].map { |reason| code(reason) }.join("; ")) ]
          end
          table(%w[Category Path Evidence], rows)
        end

        def unread_inputs(problems)
          return if problems.empty?

          items = problems.map { |problem| "- #{code(problem["path"])}: #{code(problem["message"])}" }
          [ "These inputs could not be read, so the map may be incomplete:", "", *items ].join("\n")
        end

        def agent_inventory
          [ "## Agent inventory", "### Configured in the repository", configured_agents,
            "### Observed in merged pull requests", observed_agents ].join("\n\n")
        end

        def configured_agents
          configuration = report.agent_configuration

          case configuration.fetch("status")
          when "none_found" then "No agent configuration was found in the repository."
          when "not_evaluated" then "Not evaluated."
          else configuration_table(configuration.fetch("files"))
          end
        end

        def configuration_table(files)
          rows = files.map { |file| [ KIND_LABELS.fetch(file["kind"]), cell(code(file["path"])), file_note(file) ] }
          table(%w[Kind Path Notes], rows)
        end

        def file_note(file)
          return cell("Could not be parsed: #{code(file["error"])}") unless file["parsed"]
          return "Parsed" unless file["kind"] == "codeowners"

          file["summary"]["effective"] ? "Effective" : "Ignored by GitHub, another CODEOWNERS takes precedence"
        end

        def observed_agents
          return "Not evaluated: #{view.pulls_reason}." unless view.pulls_evaluated?

          agents = view.observed_agents
          return "No agent involvement detected in the merged pull requests read." if agents.empty?

          rows = agents.map do |agent|
            [ cell(code(agent.name)), agent.pulls.to_s, agent.strong ? "Strong" : "Weak only" ]
          end
          table([ "Agent", "Pull requests", "Strongest signal" ], rows)
        end

        def pull_request_sample
          return "## Pull request sample\n\nNot evaluated: #{view.pulls_reason}." unless view.pulls_evaluated?

          rows = view.pull_rows
          return "## Pull request sample\n\nNo pull requests were merged in the window." if rows.empty?

          [ "## Pull request sample", window_sentence, pull_table(rows) ].join("\n\n")
        end

        def window_sentence
          window = view.window
          capped = " The cap was reached, so older merges in the window were not read." if window["reached_max_pulls"]
          "Pull requests merged into the default branch since #{window["since"][0, 10]}, newest first, " \
            "at most #{window["max_pulls"]}.#{capped}"
        end

        def pull_table(rows)
          table(
            [ "#", "Title", "Author", "Merged", "Agent signals", "Human approval", "Sensitive paths" ],
            rows.map { |row| pull_cells(row) }
          )
        end

        def pull_cells(row)
          [ row.number.to_s, cell(code(row.title)), cell(code(row.author)), row.merged_on, cell(agent_cell(row)),
            row.human_approval ? "Yes" : "**No**", sensitive_cell(row) ]
        end

        def agent_cell(row)
          return "None" if row.agents.empty?

          "#{row.agents.map { |agent| code(agent) }.join(", ")} (#{row.strength})"
        end

        def sensitive_cell(row)
          labels = row.sensitive_categories.map { |category| view.category_label(category) }
          "#{labels.empty? ? "None" : labels.join(", ")}#{" (file list truncated)" if row.files_truncated}"
        end

        def control_mapping
          sections = view.controls_by_framework.map do |framework, controls|
            rows = controls.map do |control|
              [ control["id"], control["title"], control["findings"].to_s,
                cell(control["rules"].map { |rule| code(rule) }.join(", ")) ]
            end
            "### #{framework}\n\n#{table(%w[Control Title Findings Rules], rows)}"
          end

          [ "## Control mapping", CONTROLS_INTRO, *sections ].join("\n\n")
        end
      end
    end
  end
end
