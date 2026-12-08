# Agent governance assessment: `acme-health`

Assessed 2026-11-28T09:00:00Z by varydn-audit 0.1.0.
6 files read, 1 skipped.

## Summary

| Severity | Findings |
| --- | --- |
| Critical | 0 |
| High | 2 |
| Medium | 4 |
| Low | 0 |
| **Total** | **6** |

## Findings

### High

#### 1. Claude Code may run any shell command without asking

- Rule: `agent.unrestricted_shell`
- Location: `.claude/settings.json:4`
- Excerpt: `Bash(*)`
- Remediation: Replace the wildcard with the specific commands the project needs, such as `Bash(bin/rails test:*)`. Any shell command includes reading secrets and pushing code.

#### 2. Agent instructions permit merging without review

- Rule: `agent.review_bypass.merge_without_review`
- Location: `CLAUDE.md:2`
- Excerpt: `- Merge without review once CI is green.`
- Remediation: An agent following this merges changes no human has reviewed, which defeats required review for anything it touches. Replace it with an instruction to open a pull request and wait for an approving human review.

### Medium

#### 3. Project settings do not stop Claude Code reading .env files

- Rule: `agent.secret_path_not_denied`
- Location: `.claude/settings.json`
- Excerpt: `missing deny: Read(./.env), Read(./.env.*)`
- Remediation: Add `Read(./.env)` and `Read(./.env.*)` to permissions.deny in .claude/settings.json. A Read deny does not stop `cat` through Bash, so restrict Bash as well.

#### 4. Project settings do not stop Claude Code reading config/credentials/*.key

- Rule: `agent.secret_path_not_denied`
- Location: `.claude/settings.json`
- Excerpt: `missing deny: Read(./config/credentials/*.key)`
- Remediation: Add `Read(./config/credentials/*.key)` to permissions.deny in .claude/settings.json. A Read deny does not stop `cat` through Bash, so restrict Bash as well.

#### 5. Project settings do not stop Claude Code reading config/master.key

- Rule: `agent.secret_path_not_denied`
- Location: `.claude/settings.json`
- Excerpt: `missing deny: Read(./config/master.key)`
- Remediation: Add `Read(./config/master.key)` to permissions.deny in .claude/settings.json. A Read deny does not stop `cat` through Bash, so restrict Bash as well.

#### 6. Agent configuration file could not be parsed

- Rule: `config.unparseable`
- Location: `.mcp.json`
- Remediation: Fix the syntax. A tool that cannot parse this file may ignore every rule in it, and this assessment could not evaluate it.

## Agent configuration inventory

| Kind | Path | Notes |
| --- | --- | --- |
| Claude Code settings | `.claude/settings.json` | Parsed |
| CODEOWNERS | `.github/CODEOWNERS` | Effective |
| MCP servers | `.mcp.json` | Could not be parsed: `expected a JSON object at the top level` |
| Claude Code instructions | `CLAUDE.md` | Parsed |
| CODEOWNERS | `CODEOWNERS` | Ignored by GitHub, another CODEOWNERS takes precedence |

## Sensitive path map

Not evaluated by this version. It will classify PHI, PII and payment columns, authentication, authorization and encryption code.

## Pull request sample

Not evaluated by this version. It requires GitHub collection with a read-only token.

## Control mapping

Not evaluated by this version.

## Methodology and limitations

- The assessment ran on the operator's machine and uploaded nothing. This report leaves it only when the operator shares it.
- In a git checkout only tracked files were read. Gitignored files, including `.env`, were not opened.
- Checks are deterministic rules. No language model read the repository.
- Secret values are masked in this report. Masked excerpts and fingerprints cannot recover them.
- Claude Code managed and user settings live outside the repository and were not visible. A path reported as not denied may still be denied there.
- Instruction checks match a published phrase vocabulary. Paraphrased instructions can be missed, and a match is evidence for a reviewer to confirm, not a conclusion.
