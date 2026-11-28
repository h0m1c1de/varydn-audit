require "yaml"

module Varydn
  module Audit
    module Checks
      # Instructions telling an agent it may get a change past review. Matched
      # against a phrase vocabulary in data/review_bypass.yml rather than
      # judged, so the result is deterministic and the vocabulary is
      # reviewable. Whether an instruction actually contradicts CODEOWNERS is
      # left to the reviewer reading the report.
      module ReviewBypass
        VOCABULARY_PATH = File.expand_path("../../../../data/review_bypass.yml", __dir__)
        INSTRUCTION_KINDS = %w[
          claude_instructions agents_instructions cursor_rule cursor_legacy_rules
          copilot_instructions copilot_path_instructions
        ].freeze
        SENTENCE_BREAK = /(?<=[.!?;])\s+/

        Phrase = Data.define(:id, :severity, :title, :why, :patterns)

        module_function

        def call(subject)
          entries = subject.agent_configuration.entries.select { |entry| INSTRUCTION_KINDS.include?(entry.kind) }

          entries.flat_map do |entry|
            file = subject.repository.files.find { |candidate| candidate.path == entry.path }
            file ? findings_for(entry, file.read.scrub) : []
          end
        end

        def findings_for(entry, text)
          secrets = AgentConfiguration::Entry.redactable(entry.secret_hits)

          text.each_line.with_index(1).flat_map do |line, number|
            phrases.filter_map do |phrase|
              matched = permitted_match(phrase, line)
              finding(entry, phrase, matched, line:, number:, secrets:) if matched
            end
          end
        end

        # The first match in any sentence of the line that is not negated.
        def permitted_match(phrase, line)
          line.split(SENTENCE_BREAK).each do |sentence|
            phrase.patterns.each do |pattern|
              sentence.to_enum(:scan, pattern).each do
                match = Regexp.last_match
                return match[0] unless negated?(sentence[0, match.begin(0)])
              end
            end
          end
          nil
        end

        def negated?(prefix)
          window = prefix.downcase.split.last(vocabulary.fetch("negation_window_words")).join(" ")
          negations.any? { |negation| window.match?(negation) }
        end

        def finding(entry, phrase, matched, line:, number:, secrets:)
          Finding.new(
            rule_id: "agent.review_bypass.#{phrase.id}", category: "agent_instructions", severity: phrase.severity,
            title: phrase.title, file: entry.path, line: number, excerpt: line, secrets:,
            evidence: { "class" => phrase.id, "matched" => Redaction.mask_all(matched.strip, secrets) },
            remediation: "#{phrase.why} Remove the instruction, or replace it with one that keeps a human " \
                         "reviewer in the loop."
          )
        end

        def phrases
          @phrases ||= vocabulary.fetch("classes").map do |id, definition|
            Phrase.new(
              id:, severity: definition.fetch("severity"), title: definition.fetch("title"),
              why: definition.fetch("why"),
              patterns: definition.fetch("patterns").map { |pattern| Regexp.new(pattern, Regexp::IGNORECASE) }
            )
          end.freeze
        end

        def negations
          @negations ||= vocabulary.fetch("negations").map { |negation| /(?:\A|\s)#{Regexp.escape(negation)}\b/ }
        end

        def vocabulary
          @vocabulary ||= YAML.safe_load_file(VOCABULARY_PATH, aliases: false).freeze
        end
      end
    end
  end
end
