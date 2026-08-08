# skills

Agent skills for [Claude Code](https://claude.com/claude-code) and compatible
harnesses (OpenCode, Codex, Cursor, and [70+ others](https://github.com/vercel-labs/skills#supported-agents)).

## Install

Install with [`npx skills`](https://github.com/vercel-labs/skills):

```bash
# Install every skill in this repo (interactive agent/scope prompts)
npx skills add phenasdev/skills

# Install all skills, no prompts
npx skills add phenasdev/skills --all

# Install one skill by name
npx skills add phenasdev/skills --skill triage

# Install a whole category
npx skills add phenasdev/skills --skill '*' # then filter, or point at a category path directly:
npx skills add https://github.com/phenasdev/skills/tree/main/matt-pocock

# Install to specific agents only
npx skills add phenasdev/skills -a claude-code -a codex

# Global install (available in every project)
npx skills add phenasdev/skills -g
```

Skills are organized in category subfolders (`matt-pocock/`, `caveman/`,
`orchestration/`, `notes/`) plus a couple flat at the root. `npx skills`
resolves categories by each skill's `name` frontmatter field, not by path, so
this layout installs flat into whichever agent directory you target (e.g.
`.claude/skills/<name>/SKILL.md`) — no manual flattening needed. See
[`npx skills`'s discovery rules](https://github.com/vercel-labs/skills#skill-discovery)
for the depth limits if you add more nesting.

## Skills

### matt-pocock/

Idea → ship engineering flow. Start with [`ask-matt`](./matt-pocock/ask-matt)
if you're not sure which one fits.

| Skill | Description |
| --- | --- |
| [`ask-matt`](./matt-pocock/ask-matt) | Ask which skill or flow fits your situation. A router over the skills in this repo. |
| [`setup-matt-pocock-skills`](./matt-pocock/setup-matt-pocock-skills) | Configure this repo for the engineering skills — issue tracker, triage labels, domain doc layout. Run once first. |
| [`grilling`](./matt-pocock/grilling) | Grill the user relentlessly about a plan, decision, or idea to stress-test their thinking. |
| [`grill-me`](./matt-pocock/grill-me) | A relentless interview to sharpen a plan or design (stateless). |
| [`grill-with-docs`](./matt-pocock/grill-with-docs) | Same interview as `grill-me`, but also creates docs (ADRs and glossary) as it goes. |
| [`to-spec`](./matt-pocock/to-spec) | Turn the current conversation into a spec and publish it to the issue tracker. |
| [`to-tickets`](./matt-pocock/to-tickets) | Break a plan/spec into tracer-bullet tickets, each declaring its blocking edges. |
| [`to-questionnaire`](./matt-pocock/to-questionnaire) | Turn a decision you can't fully answer into a questionnaire for someone else. |
| [`implement`](./matt-pocock/implement) | Implement a piece of work based on a spec or set of tickets. |
| [`tdd`](./matt-pocock/tdd) | Test-driven development — red-green-refactor. |
| [`code-review`](./matt-pocock/code-review) | Review changes since a fixed point along two axes: Standards and Spec. |
| [`triage`](./matt-pocock/triage) | Move issues and external PRs through a state machine of triage roles. |
| [`diagnosing-bugs`](./matt-pocock/diagnosing-bugs) | Diagnosis loop for hard bugs and performance regressions. |
| [`improve-codebase-architecture`](./matt-pocock/improve-codebase-architecture) | Scan a codebase for deepening opportunities, report them, grill through the chosen one. |
| [`wayfinder`](./matt-pocock/wayfinder) | Plan a huge chunk of work as a shared map of decision tickets, resolved one at a time. |
| [`domain-modeling`](./matt-pocock/domain-modeling) | Build and sharpen a project's domain model / ubiquitous language. |
| [`codebase-design`](./matt-pocock/codebase-design) | Shared vocabulary for designing deep modules. |
| [`prototype`](./matt-pocock/prototype) | Build a throwaway prototype to answer a design question. |
| [`research`](./matt-pocock/research) | Investigate a question against primary sources; leaves a cited Markdown file. |
| [`wizard`](./matt-pocock/wizard) | Generate an interactive bash wizard for steps only a human can take. |
| [`wait-what`](./matt-pocock/wait-what) | Re-pitch a message that didn't land, in plain English. |
| [`teach`](./matt-pocock/teach) | Teach the user a new skill or concept, within this workspace. |
| [`writing-for-agents`](./matt-pocock/writing-for-agents) | Writing documents for agents — skills, AGENTS.md, CLAUDE.md. |
| [`writing-great-skills`](./matt-pocock/writing-great-skills) | Reference for writing and editing skills well. |
| [`resolving-merge-conflicts`](./matt-pocock/resolving-merge-conflicts) | Resolve an in-progress git merge/rebase conflict, hunk by hunk. |
| [`handoff`](./matt-pocock/handoff) | Compact the current conversation into a handoff document for another agent. |

### caveman/

Ultra-compressed communication mode and its tooling.

| Skill | Description |
| --- | --- |
| [`caveman`](./caveman) | Ultra-compressed communication mode. Cuts token usage ~75% while keeping full technical accuracy. |
| [`cavecrew`](./caveman/cavecrew) | Decision guide for delegating to caveman-style subagents (investigator/builder/reviewer). |
| [`caveman-commit`](./caveman/caveman-commit) | Ultra-compressed commit message generator, Conventional Commits format. |
| [`caveman-compress`](./caveman/caveman-compress) | Compress natural language memory files (CLAUDE.md, todos) into caveman format. |
| [`caveman-help`](./caveman/caveman-help) | Quick-reference card for all caveman modes, skills, and commands. |
| [`caveman-review`](./caveman/caveman-review) | Ultra-compressed code review comments. |
| [`caveman-stats`](./caveman/caveman-stats) | Show real token usage and estimated savings for the current session. |

### orchestration/

| Skill | Description |
| --- | --- |
| [`herdr`](./orchestration/herdr) | Control Herdr, a terminal multiplexer for coding agents. |
| [`devin-subagent`](./orchestration/devin-subagent) | Launch Devin CLI as a subagent from another agent. |
| [`ralph-herdr`](./orchestration/ralph-herdr) | Run unattended parallel Ralph loops over a repo, one git worktree and Herdr workspace per lane. |

### notes/

| Skill | Description |
| --- | --- |
| [`obsidian-vault`](./notes/obsidian-vault) | Search, create, and manage notes in the Obsidian vault with wikilinks and index notes. |
