# PRD — <project name>

## Context

<One paragraph: what this project is, what stack, what "done" means overall.>

## Conventions

- Test command: `<e.g. npm test>`
- Type check command: `<e.g. npm run typecheck>`
- <anything a fresh agent with no memory of previous iterations must know>

## Tasks

Ordered by priority. Highest priority first. A lane claims one task per
iteration. Prefer tasks that touch disjoint files so parallel lanes do not
collide on merge.

- [ ] **setup-config** — <what to build, and how to verify it>
- [ ] **user-model** — <what to build, and how to verify it>
- [ ] **auth-endpoints** — <what to build, and how to verify it>

## Out of scope

- <things Ralph must not do>
