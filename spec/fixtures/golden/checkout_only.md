# Agent governance assessment: `acme-health`

Assessed 2026-11-28T09:00:00Z by varydn-audit 0.1.2.
6 files read, 1 skipped.

## Executive summary

6 findings: 0 critical, 2 high, 4 medium, 0 low.

The policy checks did not run.

Merged pull requests were not read: GitHub was not read.

| Severity | Findings |
| --- | --- |
| Critical | 0 |
| High | 2 |
| Medium | 4 |
| Low | 0 |
| **Total** | **6** |

Highest risks:

1. **Claude Code may run any shell command without asking** (high, 1 finding)
2. **Agent instructions permit merging without review** (high, 1 finding)

## Policy checks

Not evaluated.

## Findings by severity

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

## Sensitive path map

Not evaluated.

## Agent inventory

### Configured in the repository

| Kind | Path | Notes |
| --- | --- | --- |
| Claude Code settings | `.claude/settings.json` | Parsed |
| CODEOWNERS | `.github/CODEOWNERS` | Effective |
| MCP servers | `.mcp.json` | Could not be parsed: `expected a JSON object at the top level` |
| Claude Code instructions | `CLAUDE.md` | Parsed |
| CODEOWNERS | `CODEOWNERS` | Ignored by GitHub, another CODEOWNERS takes precedence |

### Observed in merged pull requests

Not evaluated: GitHub was not read.

## Pull request sample

Not evaluated: GitHub was not read.

## Control mapping

Each finding is listed against the controls it is relevant to. A listing is not a determination that a control is met or failed; that judgment belongs to the auditor.

### SOC 2

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| CC6.1 | Logical access | 4 | `agent.secret_path_not_denied`, `agent.unrestricted_shell` |
| CC6.6 | Access from outside the system boundary | 0 |  |
| CC7.1 | Detection of configuration changes | 0 |  |
| CC7.2 | Monitoring for anomalies | 0 |  |
| CC8.1 | Change management | 1 | `agent.review_bypass.merge_without_review` |

### HIPAA Security Rule

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| 164.312(a)(1) | Access control | 4 | `agent.secret_path_not_denied`, `agent.unrestricted_shell` |
| 164.312(b) | Audit controls | 0 |  |
| 164.312(c)(1) | Integrity | 1 | `agent.review_bypass.merge_without_review` |
| 164.312(d) | Person or entity authentication | 0 |  |

## Methodology and limitations

- The assessment ran on the operator's machine and uploaded nothing. This report leaves it only when the operator shares it.
- In a git checkout only tracked files were read. Gitignored files, including `.env`, were not opened.
- Checks are deterministic rules. No language model read the repository.
- Secret values are masked in this report. Masked excerpts and fingerprints cannot recover them.
- Claude Code managed and user settings live outside the repository and were not visible. A path reported as not denied may still be denied there.
- Instruction checks match a published phrase vocabulary. Paraphrased instructions can be missed, and a match is evidence for a reviewer to confirm, not a conclusion.
- Agent involvement is detected by signals and never asserted. A strong signal is an account GitHub marks as automated acting on the pull request. A weak signal is text anyone can type: a co-author trailer, a branch name or a marker in the description. An agent that leaves no signal is not seen.
- Only pull requests merged into the default branch within the window were read, newest first, up to the cap. GitHub lists at most 3,000 files of a pull request; a longer list is marked truncated.
- Branch protection and rulesets were read as they stand at the time of the assessment, not as they stood when each pull request merged.
- The sensitive path map is built from the bundle, the code that uses security gems, conventional locations and the database schema. Sensitive code outside those is not on the map. A pull request touches a lockfile sensitively only when its diff changes a security gem's lines, so routine dependency updates are not counted; a lockfile diff GitHub does not show is counted.

## Manual review notes

None provided.
