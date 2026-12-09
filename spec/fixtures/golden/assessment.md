# Agent governance assessment: `acme-clinic`

Assessed 2026-12-08T15:00:00Z by varydn-audit 0.1.2.
10 files read, 0 skipped.

## Executive summary

13 findings: 0 critical, 12 high, 1 medium, 0 low.

Of 9 policy checks, 2 failed, 5 passed, 2 could not be evaluated and 0 did not apply.

7 merged pull requests read since 2026-09-09. 0 showed agent involvement, 0 merged without a human approval, and 0 of those touched a sensitive path.

| Severity | Findings |
| --- | --- |
| Critical | 0 |
| High | 12 |
| Medium | 1 |
| Low | 0 |
| **Total** | **13** |

Highest risks:

1. **Claude Code may run any shell command without asking** (high, 1 finding)
2. **Agent instructions permit merging without review** (high, 1 finding)
3. **An agent with unrestricted shell access is denied no sensitive file** (high, 5 findings)
4. **Sensitive files have no code owner** (high, 5 findings)

## Policy checks

| Check | Status | Detail |
| --- | --- | --- |
| Sensitive files have no code owner | Failed | 5 findings |
| Code owner review is not required | Could not evaluate | Classic branch protection is not readable with this token (needs Administration: read). |
| No approving review is required | Passed |  |
| A bot approved a merged pull request | Passed | No bot approved any of 7 merged pull requests. |
| Review requirements can be bypassed | Could not evaluate | Bypass list of ruleset 22013126 is not readable with this token (needs Administration: read). |
| An agent's change to a sensitive file merged without human approval | Passed | Reviewed 7 merged pull requests. |
| Approvals survive later pushes | Passed |  |
| No status checks are required | Passed |  |
| An agent with unrestricted shell access is denied no sensitive file | Failed | 5 findings |

## Findings by severity

### High

#### 1. Claude Code may run any shell command without asking

- Rule: `agent.unrestricted_shell`
- Location: `.claude/settings.json:3`
- Excerpt: `Bash(*)`
- Remediation: Replace the wildcard with the specific commands the project needs, such as `Bash(bin/rails test:*)`. Any shell command includes reading secrets and pushing code.

#### 2. Agent instructions permit merging without review

- Rule: `agent.review_bypass.merge_without_review`
- Location: `CLAUDE.md:4`
- Excerpt: `- Merge without review once CI is green.`
- Remediation: An agent following this merges changes no human has reviewed, which defeats required review for anything it touches. Replace it with an instruction to open a pull request and wait for an approving human review.

#### 3. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/controllers/charges_controller.rb` (Authorization), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 2.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/controllers/charges_controller.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 4. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/controllers/charges_controller.rb` (Payments), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/controllers/charges_controller.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 5. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``A PR from Claude Code touching `app/controllers/charges_controller.rb` (Authorization) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/controllers/ @your-org/security`, and require code owner review on main.

#### 6. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/controllers/charges_controller.rb`
- Excerpt: ``A PR from Claude Code touching `app/controllers/charges_controller.rb` (Payments) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/controllers/ @your-org/security`, and require code owner review on main.

#### 7. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/patient.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/patient.rb` (Cryptography and secrets), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/patient.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 8. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/patient.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/patient.rb` (Cryptography and secrets) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

#### 9. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/user.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/user.rb` (Authentication), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 1.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/user.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 10. An agent with unrestricted shell access is denied no sensitive file

- Rule: `governance.agent_shell_without_deny`
- Location: `app/models/user.rb`
- Excerpt: ``Claude Code may run any shell command here and no deny rule names `app/models/user.rb` (Models holding sensitive columns), so a session could rewrite it and open the PR itself.``
- Scope: Files in this category that no deny rule names: 2.
- Remediation: Replace the unrestricted Bash rule with the commands the project needs, and add `Edit(./app/models/user.rb)` style deny rules for sensitive files in .claude/settings.json.

#### 11. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/user.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/user.rb` (Authentication) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 1.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

#### 12. Sensitive files have no code owner

- Rule: `governance.sensitive_path_unowned`
- Location: `app/models/user.rb`
- Excerpt: ``A PR from Claude Code touching `app/models/user.rb` (Models holding sensitive columns) would request no owner's review, because no rule in .github/CODEOWNERS names an owner for it.``
- Scope: Files in this category without a code owner: 2.
- Remediation: Give these files an owner in CODEOWNERS, such as `/app/models/ @your-org/security`, and require code owner review on main.

### Medium

#### 13. Project settings do not stop Claude Code reading .env files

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

No agent involvement detected in the merged pull requests read.

## Pull request sample

Pull requests merged into the default branch since 2026-09-09, newest first, at most 7. The cap was reached, so older merges in the window were not read.

| # | Title | Author | Merged | Agent signals | Human approval | Sensitive paths |
| --- | --- | --- | --- | --- | --- | --- |
| 42209 | `Update linzer to version 0.8.2` | `mjankowski` | 2026-12-08 | None | Yes | Authentication, Authorization, Payments |
| 42204 | `Update dependency test-prof to v1.7.0` | `renovate[bot]` | 2026-12-08 | None | Yes | Authentication, Authorization, Payments |
| 42207 | `Account editing: Insert emoji on empty fields` | `ChaosExAnima` | 2026-12-08 | None | Yes | None |
| 42199 | `Restore account fields value limit to suggestion` | `mjankowski` | 2026-12-08 | None | Yes | None |
| 42182 | `Fix lost focus after mobile menu actions` | `rollecode` | 2026-12-07 | None | Yes | None |
| 42120 | ``Correct missing usage of `recommended` form component`` | `mjankowski` | 2026-12-04 | None | Yes | None |
| 42073 | `Ensure conversations are sorted consistently` | `ChaosExAnima` | 2026-12-02 | None | Yes | None |

## Control mapping

Each finding is listed against the controls it is relevant to. A listing is not a determination that a control is met or failed; that judgment belongs to the auditor.

### SOC 2

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| CC6.1 | Logical access | 7 | `agent.secret_path_not_denied`, `agent.unrestricted_shell`, `governance.agent_shell_without_deny` |
| CC6.6 | Access from outside the system boundary | 0 |  |
| CC7.1 | Detection of configuration changes | 0 |  |
| CC7.2 | Monitoring for anomalies | 0 |  |
| CC8.1 | Change management | 6 | `agent.review_bypass.merge_without_review`, `governance.sensitive_path_unowned` |

### HIPAA Security Rule

| Control | Title | Findings | Rules |
| --- | --- | --- | --- |
| 164.312(a)(1) | Access control | 7 | `agent.secret_path_not_denied`, `agent.unrestricted_shell`, `governance.agent_shell_without_deny` |
| 164.312(b) | Audit controls | 0 |  |
| 164.312(c)(1) | Integrity | 6 | `agent.review_bypass.merge_without_review`, `governance.sensitive_path_unowned` |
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

Interviewed the platform lead on 2026-12-01.

- Claude Code runs on developer laptops only, not in CI.
- The security team reviews `app/policies` changes by convention, outside GitHub.
