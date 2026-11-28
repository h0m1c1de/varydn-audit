module Varydn
  module Audit
    class AgentConfiguration
      # One agent configuration file. Secrets found in it are masked out of its
      # summary and parse error before either is stored, so nothing downstream
      # can serialize them.
      Entry = Data.define(:kind, :path, :summary, :error, :error_line, :secret_hits) do
        def self.build(kind, file)
          text = file.read.scrub
          hits = Secrets.distinct(Secrets.scan(text) + Secrets.literals(literal_pairs(kind, text), text))
          secrets = redactable(hits)

          summarize(kind, text) => { summary:, error:, error_line: }
          new(kind:, path: file.path, summary: mask(summary, secrets), error: mask(error, secrets), error_line:,
              secret_hits: hits)
        end

        def self.summarize(kind, text)
          { summary: Summaries.public_send(KINDS.fetch(kind).last, text), error: nil, error_line: nil }
        rescue ParseError => error
          { summary: nil, error: error.message, error_line: error.line }
        end

        # Values in env and headers blocks, where an agent's credentials are
        # most often pasted. A file that does not parse yields none; its lines
        # are still covered by the line rules.
        def self.literal_pairs(kind, text)
          case kind
          when "claude_settings", "claude_local_settings"
            Summaries.hash(Documents.json_object(text)["env"]).to_a
          when "mcp_config" then server_literal_pairs(Documents.json_object(text)["mcpServers"])
          else []
          end
        rescue ParseError
          []
        end

        def self.server_literal_pairs(servers)
          Summaries.hash(servers).values.grep(Hash).flat_map do |server|
            Summaries.hash(server["env"]).to_a + Summaries.hash(server["headers"]).to_a
          end
        end

        def self.redactable(hits)
          hits.select { |hit| hit.rule.redact }.map(&:sensitive)
        end

        def self.mask(value, secrets)
          case value
          when Hash then value.transform_values { |nested| mask(nested, secrets) }
          when Array then value.map { |nested| mask(nested, secrets) }
          when String then Redaction.mask_all(value, secrets)
          else value
          end
        end

        def parsed?
          error.nil?
        end

        def secret_findings
          secrets = Entry.redactable(secret_hits)
          secret_hits.map { |hit| hit.to_finding(path, secrets:) }
        end

        def as_json
          { "kind" => kind, "path" => path, "parsed" => parsed?, "summary" => summary, "error" => error }
        end
      end
    end
  end
end
