module Varydn
  module Audit
    module Secrets
      # Ordered most specific first: .distinct keeps the earliest rule when two
      # match the same secret.
      RULES = [
        Rule.new(
          id: "secret.aws_access_key_id", severity: "critical", title: "Hardcoded AWS access key id",
          pattern: /\bAKIA[0-9A-Z]{16}\b/, redact: true, refine: nil,
          remediation: "Rotate the key immediately, then read it from the environment or an IAM role. " \
                       "Assume it is compromised: it is in your git history."
        ),
        Rule.new(
          id: "secret.private_key_block", severity: "critical", title: "Private key committed in source",
          pattern: /-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY-----/, redact: false, refine: nil,
          remediation: "Rotate the key pair and remove the file from git history. " \
                       "A key in the working tree is a key in every clone."
        ),
        Rule.new(
          id: "secret.github_token", severity: "critical", title: "Hardcoded GitHub token",
          pattern: /\bgh[pousr]_[A-Za-z0-9]{36,}\b/, redact: true, refine: nil,
          remediation: "Revoke the token in GitHub settings and issue a new one held in the environment."
        ),
        Rule.new(
          id: "secret.slack_token", severity: "critical", title: "Hardcoded Slack token",
          pattern: /\bxox[baprs]-[A-Za-z0-9-]{10,}\b/, redact: true, refine: nil,
          remediation: "Revoke the token in the Slack app configuration and move it to the environment."
        ),
        Rule.new(
          id: "secret.stripe_live_key", severity: "critical", title: "Hardcoded live Stripe key",
          pattern: /\b[sr]k_live_[A-Za-z0-9]{16,}\b/, redact: true, refine: nil,
          remediation: "Roll the key in the Stripe dashboard now. " \
                       "A live key in source is a payments incident, not a code smell."
        ),
        Rule.new(
          id: "secret.url_credentials", severity: "high", title: "Password embedded in a URL",
          pattern: %r{\b[a-z][a-z0-9+.-]*://[^/\s:@"']+:([^/\s@"']+)@}i, redact: true,
          refine: ->(line, value) { real_secret?(line, value) },
          remediation: "Move the password to the environment and build the URL at runtime, " \
                       "then rotate the password currently in the file."
        ),
        Rule.new(
          id: "secret.generic_assignment", severity: "high", title: "Secret assigned a literal value",
          pattern: /\b(?:secret|password|passwd|api[_-]?key|access[_-]?key|private[_-]?key|auth[_-]?token|token)\b
                    [^:=\n]{0,20}[:=]\s*["']([^"'\n]{12,})["']/ix,
          redact: true, refine: ->(line, value) { real_secret?(line, value) },
          remediation: "Read the value from the environment or a secrets manager, " \
                       "and rotate whatever is currently in the file."
        )
      ].freeze

      ENV_LITERAL = Rule.new(
        id: "secret.agent_env_literal", severity: "high", title: "Secret value written into agent configuration",
        pattern: nil, redact: true, refine: nil,
        remediation: "Reference the value from the environment (`${VAR}`) instead of writing it into the file, " \
                     "and rotate the value currently committed."
      )

      ORDER = (RULES + [ ENV_LITERAL ]).each_with_index.to_h { |rule, index| [ rule.id, index ] }.freeze
    end
  end
end
