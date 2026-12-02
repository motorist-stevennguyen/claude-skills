---
type: tool_order
before: { tool: Write, input_match: '02-plan\.md' }
after: { tool: Agent, input_match: '"(?:devflow:)?tech-lead-reviewer"' }
arm: both
---
