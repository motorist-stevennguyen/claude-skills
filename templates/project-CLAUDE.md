<!-- devflow: project facts. Paste into your repo's CLAUDE.md (or AGENTS.md) and fill in.
     Delete any line that doesn't apply. See docs/project-setup.md in the devflow repo. -->

## For devflow (ship-change and its agents)

Test command: <e.g. npm test | bundle exec rspec | go test ./... | make test>
Targeted tests: <e.g. npx jest <path> | bundle exec rspec <file>>
Lint and type check: <e.g. npm run lint && npx tsc --noEmit>

**Never run here:** <e.g. deploys, `rails db:migrate` against shared DBs, `terraform apply`, scripts that call real payment or SMS providers, `npm install` of new packages>

**Consumers of this repo** (regression-reviewer traces these):
- <mobile app repo or path> — reads <the /api/v1 responses>
- <other service> — consumes <the order.created event>

**Branches and commits:** <e.g. branch `feat/<ticket>-<slug>`; commit format `type(scope): subject`; PRs target `develop`>

**Pre-push review:** <path to your pre-push checklist, e.g. docs/ai/pre-push-review.md. pr-gate follows it exactly. Leave this out to use pr-gate's default.>

**Known traps:** <e.g. `User#status` is an integer enum that the mobile app matches by number; never reorder it>
