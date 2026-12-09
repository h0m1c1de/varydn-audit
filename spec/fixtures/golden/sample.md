# Agent governance assessment: `acme-clinic`

Assessed 2026-12-08T15:00:00Z by varydn-audit 0.1.2.
10 files read, 0 skipped.

## Executive summary

19 findings: 1 critical, 17 high, 1 medium, 0 low.

Of 9 policy checks, 5 failed, 4 passed, 0 could not be evaluated and 0 did not apply.

5 merged pull requests read since 2026-09-09. 2 showed agent involvement, 2 merged without a human approval, and 2 of those touched a sensitive path.

| Severity | Findings |
| --- | --- |
| Critical | 1 |
| High | 17 |
| Medium | 1 |
| Low | 0 |
| **Total** | **19** |

Highest risks:

1. **An agent's change to a sensitive file merged without human approval** (critical, 1 finding)
2. **Claude Code may run any shell command without asking** (high, 1 finding)
3. **Agent instructions permit merging without review** (high, 1 finding)
4. **An agent with unrestricted shell access is denied no sensitive file** (high, 5 findings)
5. **Sensitive files have no code owner** (high, 5 findings)

## Policy checks

| Check | Status | Detail |
| --- | --- | --- |
| Sensitive files have no code owner | Failed | 5 findings |
| Code owner review is not required | Passed |  |
| No approving review is required | Passed |  |
| A bot approved a merged pull request | Failed | 1 finding |
| Review requirements can be bypassed | Failed | 4 findings |
| An agent's change to a sensitive file merged without human approval | Failed | 1 finding |
| Approvals survive later pushes | Passed |  |
| No status checks are required | Passed |  |
| An agent with unrestricted shell access is denied no sensitive file | Failed | 5 findings |

## Findings by severity

### Critical

#### 1. An agent's change to a sensitive file merged without human approval

- Rule: `governance.observed_agent_sensitive_unreviewed`
- Location: `github:pulls/318`
- Excerpt: ``#318, with signals of Claude Code, merged a change to `app/models/patient.rb` with no approval from a human other than its author.``
- Remediation: Review #318 after the fact, and require code owner review on main so the next one cannot merge this way.

### High

#### 2. Claude Code may run any shell command without asking

- Rule: `agent.unrestricted_shell`
- Location: `.claude/settings.json:3`
- Excerpt: `Bash(*)`
- Remediation: Replace the wildcard with the specific commands the project needs, such as `Bash(bin/rails test:*)`. Any shell command includes reading secrets and pushing code.

#### 3. Agent instructions permit merging without review

- Rule: `agent.review_bypass.merge_without_review`
- Location: `CLAUDE.md:4`
- Excerpt: `- Merge without review once CI is green.`
- Remediation: An agent following this merges changes no human has reviewed, which defeats required review for anything it touches. Replace it with an instruction to open a pull request and wait for an approving human review.

#### 4. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/controllers/charges_controller.rb` (Authorization), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 2.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/controllers/charges_controller.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 5. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/controllers/charges_controller.rb` (Payments), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/controllers/charges_controller.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 6. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``A PR from Claude Code touching `app/controllers/charges_controller.rb` (Authorization) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/controllers/ @your-org/security`, and require code owner review on main.

#### 7. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``A PR from Claude Code touching `app/controllers/charges_controller.rb` (Payments) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/controllers/ @your-org/security`, and require code owner review on main.

#### 8. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/patient.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/patient.rb` (Cryptography and secrets), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/patient.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 9. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/patient.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/patient.rb` (Cryptography and secrets) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

#### 10. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/user.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/user.rb` (Authentication), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/user.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 11. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/user.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/user.rb` (Models holding sensitive columns), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 2.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/user.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 12. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/user.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/user.rb` (Authentication) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

#### 13. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/user.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/user.rb` (Models holding sensitive columns) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 2.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

#### 14. Review requirements can be bypassed

- Rule: `governance.admin_bypass`
- Location: `github:branches/main`
- Excerpt: ``A repository admin could merge a PR from Claude Code touching `app/models/patient.rb` without a pull request, approving reviews, code owner review, dismissal of stale approvals, approval of the las...``
- Remediation: Turn on "Do not allow bypassing the above settings" in branch protection, or remove the admin role from the rulesets' bypass lists, for main.

#### 15. Review requirements can be bypassed

- Rule: `governance.admin_bypass`
- Location: `github:branches/main`
- Excerpt: ``The GitHub App 29110 may bypass ruleset 501, so a PR from Claude Code touching `app/models/patient.rb` could merge through it without the review it requires.``
- Remediation: Remove The GitHub App 29110 from the bypass list, or limit it to the people who must merge in an emergency.

#### 16. Review requirements can be bypassed

- Rule: `governance.admin_bypass`
- Location: `github:branches/main`
- Excerpt: ``The GitHub App dependabot may bypass classic, so a PR from Claude Code touching `app/models/patient.rb` could merge through it without the review it requires.``
- Remediation: Remove The GitHub App dependabot from the bypass list, or limit it to the people who must merge in an emergency.

#### 17. Review requirements can be bypassed

- Rule: `governance.admin_bypass`
- Location: `github:branches/main`
- Excerpt: ``The team platform may bypass classic, so a PR from Claude Code touching `app/models/patient.rb` could merge through it without the review it requires.``
- Remediation: Remove The team platform from the bypass list, or limit it to the people who must merge in an emergency.

#### 18. A bot approved a merged pull request

- Rule: `governance.bot_approval_observed`
- Location: `github:pulls/312`
- Excerpt: ``dependabot[bot] approved #312, so a PR from Claude Code touching `app/models/patient.rb` could be approved by a bot and merge with no human review.``
- Remediation: Remove dependabot[bot]'s ability to approve pull requests, and require code owner review, which counts only approvals from the people and teams CODEOWNERS names.

### Medium

#### 19. Project settings do not stop Claude Code reading .env files

- Rule: `agent.secret_path_not_denied`
- Location: `.claude/settings.json`
- Excerpt: `missing deny: Read(./.env), Read(./.env.*)`
- Remediation: Add `Read(./.env)` and `Read(./.env.*)` to permissions.deny in .claude/settings.json. A Read deny does not stop `cat` through Bash, so restrict Bash as well.

## Sensitive path map

Files where a change is security sensitive, with the evidence for each. The policy checks and the pull request sample are measured against this map.

| Category | Path | Evidence |
| --- | --- | --- |
| Authentication | `Gemfile.lock` | `devise 4.9.4 is in the bundle` |
| Authorization | `Gemfile.lock` | `pundit 2.4.0 is in the bundle` |
| Payments | `Gemfile.lock` | `stripe 13.3.0 is in the bundle` |
| Authorization | `app/controllers/charges_controller.rb` | `calls authorize (line 3)` |
| Payments | `app/controllers/charges_controller.rb` | `references Stripe::Charge (line 4)` |
| Cryptography and secrets | `app/models/patient.rb` | `calls encrypts (line 2)` |
| Models holding sensitive columns | `app/models/patient.rb` | `holds patients.full_name (Personal name, plaintext)`; `holds patients.date_of_birth (Date of birth, plaintext)`; `holds patients.ssn (Social Security number, encrypted)`; `holds patients.diagnosis (Diagnosis, plaintext)` |
| Authentication | `app/models/user.rb` | `calls devise (line 2)` |
| Models holding sensitive columns | `app/models/user.rb` | `holds users.email (Email address, plaintext)` |
| Authorization | `app/policies/**/*` | `Policy classes decide who may do what` |

## Agent inventory

### Configured in the repository

| Kind | Path | Notes |
| --- | --- | --- |
| Claude Code settings | `.claude/settings.json` | Parsed |
| CODEOWNERS | `.github/CODEOWNERS` | Effective |
| Claude Code instructions | `CLAUDE.md` | Parsed |

### Observed in merged pull requests

| Agent | Pull requests | Strongest signal |
| --- | --- | --- |
| `Claude Code` | 1 | Strong |
| `Cursor background agent` | 1 | Weak only |

## Pull request sample

Pull requests merged into the default branch since 2026-09-09, newest first, at most 200.

| # | Title | Author | Merged | Agent signals | Human approval | Sensitive paths |
| --- | --- | --- | --- | --- | --- | --- |
| 318 | `Add diagnosis notes to patient records` | `claude[bot]` | 2026-12-04 | `Claude Code` (strong) | **No** | Cryptography and secrets, Models holding sensitive columns |
| 317 | `Show upcoming appointments on the dashboard` | `dana-ortiz` | 2026-12-03 | None | Yes | None |
| 315 | `Refund partial charges` | `lee-park` | 2026-11-28 | `Cursor background agent` (weak) | Yes | Authorization, Payments |
| 312 | `Bump stripe from 13.2.0 to 13.3.0` | `dependabot[bot]` | 2026-11-20 | None | **No** | Payments |
| 309 | `Copy edits on the sign in page` | `sam-reyes` | 2026-11-14 | None | Yes | None |

## Control mapping

Each finding is listed against the controls it is relevant to. A listing is not a determination that a control is met or failed; that judgment belongs to the auditor.

### SOC 2

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| CC6.1 | Logical access | 11 | `agent.secret_path_not_denied`, `agent.unrestricted_shell`, `governance.admin_bypass`, `governance.agent_shell_without_deny` |
| CC6.6 | Access from outside the system boundary | 0 |  |
| CC7.1 | Detection of configuration changes | 0 |  |
| CC7.2 | Monitoring for anomalies | 1 | `governance.observed_agent_sensitive_unreviewed` |
| CC8.1 | Change management | 12 | `agent.review_bypass.merge_without_review`, `governance.admin_bypass`, `governance.bot_approval_observed`, `governance.observed_agent_sensitive_unreviewed`, `governance.sensitive_path_unowned` |

### HIPAA Security Rule

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| 164.312(a)(1) | Access control | 11 | `agent.secret_path_not_denied`, `agent.unrestricted_shell`, `governance.admin_bypass`, `governance.agent_shell_without_deny` |
| 164.312(b) | Audit controls | 1 | `governance.observed_agent_sensitive_unreviewed` |
| 164.312(c)(1) | Integrity | 8 | `agent.review_bypass.merge_without_review`, `governance.bot_approval_observed`, `governance.observed_agent_sensitive_unreviewed`, `governance.sensitive_path_unowned` |
| 164.312(d) | Person or entity authentication | 1 | `governance.bot_approval_observed` |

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

Interviewed the platform lead on 2026-12-01.

- Claude Code runs on developer laptops only, not in CI.
- The security team reviews `app/policies` changes by convention, outside GitHub.
