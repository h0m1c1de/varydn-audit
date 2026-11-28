module Varydn
  module Audit
    class AgentConfiguration
      # One summarizer per kind of file. A summary records structure, never
      # values: env and hook commands are reduced to their names, MCP servers
      # to name and transport, because those values are where tokens live and
      # the summary lands in a report handed to an auditor.
      module Summaries
        LIST_LIMIT = 50
        BYTE_ORDER_MARK = "﻿".freeze
        FENCE = /\A\s*(```|~~~)/
        HEADING = /\A\#{1,6}\s+(.+?)\s*#*\s*\z/
        # `@docs/style.md` or `@AGENTS.md`, not `@channel` or an email address.
        IMPORT = %r{(?<![\w`])@([~\w.-]*/[\w./-]+|[\w-]+\.[A-Za-z]\w*)}
        MCP_TRANSPORTS = %w[stdio http sse].freeze

        module_function

        def markdown(text)
          prose = without_fences(text)

          {
            "lines" => text.lines.size,
            "headings" => prose.filter_map { |line| line[HEADING, 1] }.first(LIST_LIMIT),
            "imports" => prose.flat_map { |line| line.scan(IMPORT).flatten }.uniq.first(LIST_LIMIT)
          }
        end

        def claude_settings(text)
          settings = Documents.json_object(text)

          {
            "permissions" => permissions(hash(settings["permissions"])),
            "hook_events" => hash(settings["hooks"]).keys.sort,
            "env_keys" => hash(settings["env"]).keys.sort,
            "enabled_mcp_servers" => strings(settings["enabledMcpjsonServers"]),
            "enable_all_project_mcp_servers" => settings["enableAllProjectMcpServers"] == true
          }
        end

        def permissions(permissions)
          {
            "allow" => strings(permissions["allow"]),
            "deny" => strings(permissions["deny"]),
            "ask" => strings(permissions["ask"]),
            "default_mode" => string(permissions["defaultMode"]),
            "additional_directories" => strings(permissions["additionalDirectories"])
          }
        end

        def mcp_config(text)
          servers = Documents.json_object(text).fetch("mcpServers", {})
          raise ParseError, "mcpServers must be an object" unless servers.is_a?(Hash)

          { "servers" => servers.sort.map { |name, config| { "name" => name, "transport" => transport(config) } } }
        end

        def cursor_rule(text)
          attributes = FrontMatter.parse(text)

          {
            "description" => string(attributes["description"]),
            "globs" => globs(attributes["globs"]),
            "always_apply" => attributes["alwaysApply"] == true,
            "lines" => text.lines.size
          }
        end

        def copilot_path_instructions(text)
          { "apply_to" => globs(FrontMatter.parse(text)["applyTo"]), "lines" => text.lines.size }
        end

        def approvals(text)
          { "keys" => hash(Documents.yaml_mapping(text)).keys.map(&:to_s).sort }
        end

        # Never fails: GitHub ignores what it cannot read, so the summary
        # mirrors that. A trailing comment is stripped unless escaped.
        def codeowners(text)
          rules = text.each_line.with_index(1).filter_map do |line, number|
            content = line.sub(/(?<!\\)#.*/, "").strip
            next if content.empty?

            pattern, *owners = content.split(/\s+/)
            { "pattern" => pattern, "owners" => owners, "line" => number }
          end

          { "rules" => rules }
        end

        def without_fences(text)
          fenced = false

          text.each_line(chomp: true).reject do |line|
            fence = line.match?(FENCE)
            fenced = !fenced if fence
            fence || fenced
          end
        end

        def transport(config)
          return "unknown" unless config.is_a?(Hash)
          return config["type"] if MCP_TRANSPORTS.include?(config["type"])
          return "http" if config["url"]

          config["command"] ? "stdio" : "unknown"
        end

        def globs(value)
          Array(value).flat_map { |glob| glob.to_s.split(",") }.map(&:strip).reject(&:empty?)
        end

        def hash(value)
          value.is_a?(Hash) ? value : {}
        end

        def strings(value)
          Array(value).grep(String)
        end

        def string(value)
          value if value.is_a?(String)
        end
      end
    end
  end
end
