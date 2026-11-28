require "uri"

module Varydn
  module Audit
    class AgentConfiguration
      # Summaries of Claude Code settings and MCP configuration. Hook commands
      # and MCP endpoints are kept, because they are code and network access
      # granted on every developer's machine and an auditor needs to see them.
      # Env values and server arguments are not. Anything the secret rules
      # find in the file is masked out of the summary by Entry.
      module ClaudeSummaries
        module_function

        def settings(text)
          settings = Documents.json_object(text)

          {
            "permissions" => permissions(Summaries.hash(settings["permissions"])),
            "hooks" => hooks(Summaries.hash(settings["hooks"])),
            "env_keys" => Summaries.hash(settings["env"]).keys.sort,
            "enabled_mcp_servers" => Summaries.strings(settings["enabledMcpjsonServers"]),
            "enable_all_project_mcp_servers" => settings["enableAllProjectMcpServers"] == true
          }
        end

        def permissions(permissions)
          {
            "allow" => Summaries.strings(permissions["allow"]),
            "deny" => Summaries.strings(permissions["deny"]),
            "ask" => Summaries.strings(permissions["ask"]),
            "default_mode" => Summaries.string(permissions["defaultMode"]),
            "additional_directories" => Summaries.strings(permissions["additionalDirectories"])
          }
        end

        # `{ "PreToolUse" => [{ "matcher" => "Bash", "hooks" => [{ "type" => "command", "command" => "..." }] }] }`
        # flattened to one row per command, events in name order.
        def hooks(events)
          events.sort.flat_map do |event, matchers|
            Array(matchers).grep(Hash).flat_map do |matcher|
              Array(matcher["hooks"]).grep(Hash).map do |hook|
                { "event" => event, "matcher" => Summaries.string(matcher["matcher"]),
                  "type" => Summaries.string(hook["type"]), "command" => Summaries.string(hook["command"]) }
              end
            end
          end
        end

        def mcp(text)
          servers = Documents.json_object(text).fetch("mcpServers", {})
          raise ParseError, "mcpServers must be an object" unless servers.is_a?(Hash)

          { "servers" => servers.sort.map { |name, config| server(name, Summaries.hash(config)) } }
        end

        # The executable only: arguments are where tokens and passwords go.
        def server(name, config)
          {
            "name" => name,
            "transport" => transport(config),
            "command" => Summaries.string(config["command"])&.split&.first,
            "url" => endpoint(config["url"])
          }
        end

        def transport(config)
          return config["type"] if Summaries::MCP_TRANSPORTS.include?(config["type"])
          return "http" if config["url"]

          config["command"] ? "stdio" : "unknown"
        end

        # Scheme, host, port and path. Credentials, query and fragment are
        # dropped, since a token in a URL lives in one of them.
        def endpoint(url)
          return unless url.is_a?(String)

          uri = URI.parse(url)
          return unless uri.host

          URI::Generic.build(scheme: uri.scheme, host: uri.host, port: uri.port == uri.default_port ? nil : uri.port,
                             path: uri.path).to_s
        rescue URI::Error
          nil
        end
      end
    end
  end
end
